import Foundation
import RealityKit
import simd

// MARK: - VFXBudgetManager
//
// A generalized, per-frame VFX budgeter for high-load visionOS scenes. Extracted from
// ZombieShooter's `VFXBudgetManager`, with the hard-coded game categories (muzzle flash, bullet
// hole, impact, blood, score text, gore splat, scorch trail) replaced by caller-registered
// `VFXCategoryConfig`s.
//
// Why this matters on Vision Pro: the headset renders at 90 Hz, so the whole-frame budget is
// ~11 ms. Spawning effects unbounded — one ragdoll/emitter/decal per kill across a multi-kill
// frame — blows that budget and drops frames. This manager holds the line three ways:
//
//   • Count cap     — at most `maxCount` live effects per category.
//   • Cooldown gate — at most one accepted spawn per `cooldown` window per category.
//   • Ring buffer   — for persistent decals, the cap evicts the OLDEST entity (FIFO) instead
//                     of refusing the newest, so fresh effects never pop out of existence.
//
// All timing flows through an injected `ClockProviding`; persistent-decal parenting flows
// through an injected `SceneAnchorProviding`. The core touches no `.shared` singleton, so it is
// fully drivable headless on macOS. Everything is `@MainActor`, matching RealityKit system ticks.

@MainActor
public final class VFXBudgetManager {

    // MARK: Tracked effect

    /// One live effect: its entity plus the time it was spawned (for TTL / FIFO ordering).
    private struct Tracked {
        let entity: Entity
        let spawnedAt: TimeInterval
    }

    // MARK: State

    private let env: any VFXEnvironment
    private var configs: [VFXCategoryID: VFXCategoryConfig] = [:]
    private var live: [VFXCategoryID: [Tracked]] = [:]
    private var lastSpawn: [VFXCategoryID: TimeInterval] = [:]

    private var clock: any ClockProviding { env.clock }

    // MARK: Init

    public init(env: any VFXEnvironment = CompositeVFXEnvironment()) {
        self.env = env
    }

    // MARK: Registration

    /// Registers (or replaces) a category's budget rules. Call once per category at setup.
    public func register(_ config: VFXCategoryConfig) {
        configs[config.id] = config
        if live[config.id] == nil { live[config.id] = [] }
        if lastSpawn[config.id] == nil { lastSpawn[config.id] = -.greatestFiniteMagnitude }
    }

    /// Registers several categories at once.
    public func register(_ configs: [VFXCategoryConfig]) {
        configs.forEach(register)
    }

    // MARK: Queries

    /// Number of currently-live effects tracked for a category.
    public func liveCount(_ id: VFXCategoryID) -> Int { live[id]?.count ?? 0 }

    /// Whether a fresh spawn would be admitted right now (cooldown + cap), without spawning.
    public func canSpawn(_ id: VFXCategoryID) -> Bool {
        guard let config = configs[id] else { return false }
        return passesCooldown(config) && passesCap(config)
    }

    // MARK: Spawning

    /// The budget gate. If the category admits a spawn now (cooldown satisfied, and — for
    /// `.rejectWhenFull` — under cap), `makeEntity` is invoked, the result is tracked, and for
    /// `.evictOldest` categories the oldest entity is FIFO-evicted to hold the cap. Returns the
    /// entity on success, or `nil` if the request was throttled or dropped (in which case
    /// `makeEntity` is never called — no wasted entity construction).
    @discardableResult
    public func requestSpawn(_ id: VFXCategoryID, makeEntity: () -> Entity) -> Entity? {
        guard let config = configs[id] else {
            assertionFailure("requestSpawn for unregistered category \(id.rawValue)")
            return nil
        }
        guard passesCooldown(config), passesCap(config) else { return nil }

        let now = clock.now()
        let entity = makeEntity()
        live[id, default: []].append(Tracked(entity: entity, spawnedAt: now))
        lastSpawn[id] = now

        if config.eviction == .evictOldest {
            evictOverflow(config)
        }
        return entity
    }

    /// Persistent surface-anchored decal convenience. Resolves the parent for the surface point
    /// through the injected `SceneAnchorProviding`, parents the decal there, orients it flat to
    /// `normal`, places it at `position`, and runs it through the same budget gate (so the
    /// category's ring buffer evicts the oldest decal when full). Returns `nil` if throttled or
    /// if no surface anchor is available at that point.
    @discardableResult
    public func requestDecal(
        _ id: VFXCategoryID,
        at position: SIMD3<Float>,
        normal: SIMD3<Float>,
        makeEntity: () -> Entity
    ) -> Entity? {
        guard let config = configs[id] else {
            assertionFailure("requestDecal for unregistered category \(id.rawValue)")
            return nil
        }
        guard passesCooldown(config), passesCap(config) else { return nil }
        guard let parent = env.anchors.decalParent(forSurfaceAt: position, normal: normal) else {
            return nil
        }

        return requestSpawn(id) {
            let decal = makeEntity()
            parent.addChild(decal)
            decal.setPosition(position, relativeTo: nil)
            decal.setOrientation(decalOrientation(towards: normal), relativeTo: nil)
            return decal
        }
    }

    // MARK: Manual lifecycle

    /// Explicitly retire a specific tracked effect (removes it from its parent and frees its
    /// slot). Use when an effect's own animation finished before its TTL — the freed slot lets a
    /// new spawn through immediately. No-op if the entity isn't tracked in that category.
    public func release(_ entity: Entity, in id: VFXCategoryID) {
        guard let idx = live[id]?.firstIndex(where: { $0.entity === entity }) else { return }
        let t = live[id]!.remove(at: idx)
        t.entity.removeFromParent()
    }

    /// Retire the oldest live effect in a category (FIFO). Returns whether one was removed.
    @discardableResult
    public func releaseOldest(in id: VFXCategoryID) -> Bool {
        guard var arr = live[id], !arr.isEmpty else { return false }
        let t = arr.removeFirst()
        live[id] = arr
        t.entity.removeFromParent()
        return true
    }

    // MARK: Per-frame update

    /// Expires TTL-bound effects whose age has exceeded their category TTL — removes each from
    /// its parent and frees its slot. Call once per frame (e.g. from a RealityKit `System` or a
    /// harness step). Persistent categories (`ttl == nil`) are untouched.
    public func update() {
        let now = clock.now()
        for (id, config) in configs {
            guard let ttl = config.ttl, var arr = live[id], !arr.isEmpty else { continue }
            // Entries are append-ordered, so oldest first: drop the expired prefix.
            var removed = false
            while let first = arr.first, now - first.spawnedAt >= ttl {
                arr.removeFirst().entity.removeFromParent()
                removed = true
            }
            if removed { live[id] = arr }
        }
    }

    // MARK: Reset

    /// Clears every category's live effects (removing them from the scene) and resets cooldown
    /// timers. Registered category configs are kept. Use on scene teardown / game reset so stale
    /// effects never linger into a fresh scene.
    public func reset() {
        for (_, arr) in live {
            for t in arr { t.entity.removeFromParent() }
        }
        for id in configs.keys {
            live[id] = []
            lastSpawn[id] = -.greatestFiniteMagnitude
        }
    }

    // MARK: Gates

    private func passesCooldown(_ config: VFXCategoryConfig) -> Bool {
        guard config.cooldown > 0 else { return true }
        let last = lastSpawn[config.id] ?? -.greatestFiniteMagnitude
        return clock.now() - last >= config.cooldown
    }

    private func passesCap(_ config: VFXCategoryConfig) -> Bool {
        switch config.eviction {
        case .rejectWhenFull: return liveCount(config.id) < config.maxCount
        case .evictOldest:    return true   // always admitted; overflow handled after spawn
        }
    }

    /// FIFO-evict oldest entities until the category is back within its cap.
    private func evictOverflow(_ config: VFXCategoryConfig) {
        guard var arr = live[config.id] else { return }
        while arr.count > config.maxCount {
            arr.removeFirst().entity.removeFromParent()
        }
        live[config.id] = arr
    }
}
