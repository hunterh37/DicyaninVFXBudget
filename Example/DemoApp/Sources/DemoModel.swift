import Foundation
import RealityKit
import simd
import UIKit
import DicyaninVFXBudget

/// Live scene-anchor adapter: parents every demo decal under one content root entity. In a real
/// app this would resolve the reconstructed mesh anchor covering the surface point; here the
/// whole demo lives under one root so it renders without a scanned room.
@MainActor
final class DemoSceneAnchors: SceneAnchorProviding {
    let root: Entity
    init(root: Entity) { self.root = root }
    func decalParent(forSurfaceAt position: SIMD3<Float>, normal: SIMD3<Float>) -> Entity? { root }
}

/// Owns the budgeter + categories and exposes spawn actions + live counts to the UI.
@MainActor
final class DemoModel: ObservableObject {

    // Categories — one ephemeral (TTL), one persistent decal (ring buffer).
    static let muzzle: VFXCategoryID = "muzzleFlash"
    static let hole:   VFXCategoryID = "bulletHole"

    let contentRoot = Entity()
    let budget: VFXBudgetManager

    @Published var muzzleCount = 0
    @Published var holeCount = 0
    @Published var lastAction = "—"

    private var rng = SystemRandomNumberGenerator()

    init() {
        let env = CompositeVFXEnvironment(
            clock: SystemClock(),
            anchors: DemoSceneAnchors(root: contentRoot)
        )
        budget = VFXBudgetManager(env: env)
        contentRoot.name = "vfxDemoRoot"

        // Ephemeral: max 3, 30 ms cooldown, auto-expires after 0.5 s, drops new when full.
        budget.register(.ephemeral(Self.muzzle, maxCount: 3, cooldown: 0.03, ttl: 0.5))
        // Persistent decal: max 12, ring-buffer evicts the oldest, never auto-expires.
        budget.register(.persistentDecal(Self.hole, maxCount: 12, cooldown: 0.02))

        startDisplayLink()
    }

    private var link: CADisplayLink?
    private var proxy: DisplayLinkProxy?

    private func startDisplayLink() {
        let proxy = DisplayLinkProxy(model: self)
        let l = CADisplayLink(target: proxy, selector: #selector(DisplayLinkProxy.step))
        l.add(to: .main, forMode: .common)
        self.proxy = proxy
        link = l
    }

    /// Per-frame: expire TTL effects (deferred queue drains via its ECS system) + refresh counts.
    func tick() {
        budget.update()
        refreshCounts()
    }

    func fireMuzzleFlash() {
        let p = randomPointOnWall()
        let e = budget.requestSpawn(Self.muzzle) { [self] in
            let flash = makeSphere(color: .init(red: 1, green: 0.6, blue: 0.1, alpha: 1), radius: 0.04)
            flash.name = "muzzle"
            contentRoot.addChild(flash)
            flash.setPosition(p, relativeTo: nil)
            return flash
        }
        lastAction = e == nil ? "muzzle THROTTLED (cap/cooldown)" : "muzzle spawned"
        refreshCounts()
    }

    func fireBulletHole() {
        let p = randomPointOnWall()
        let e = budget.requestDecal(Self.hole, at: p, normal: [0, 0, 1]) { [self] in
            let hole = makeSphere(color: .init(white: 0.1, alpha: 1), radius: 0.03)
            hole.name = "hole"
            return hole
        }
        lastAction = e == nil ? "hole THROTTLED (cooldown)" : "hole stamped (oldest evicted past cap)"
        refreshCounts()
    }

    /// Simulate a multi-kill burst: enqueue 8 heavy spawns; the queue drains a couple per frame.
    func fireBurst() {
        for _ in 0..<8 {
            DeferredVFXQueue.shared.enqueue { [self] in fireBulletHole() }
        }
        lastAction = "queued 8 heavy spawns → draining over frames"
    }

    func resetAll() {
        budget.reset()
        DeferredVFXQueue.shared.reset()
        lastAction = "reset"
        refreshCounts()
    }

    private func refreshCounts() {
        muzzleCount = budget.liveCount(Self.muzzle)
        holeCount = budget.liveCount(Self.hole)
    }

    private func randomPointOnWall() -> SIMD3<Float> {
        SIMD3(Float.random(in: -0.8...0.8, using: &rng),
              Float.random(in: 1.0...1.8, using: &rng),
              -1.5)
    }

    private func makeSphere(color: UIColor, radius: Float) -> ModelEntity {
        ModelEntity(mesh: .generateSphere(radius: radius),
                    materials: [SimpleMaterial(color: color, isMetallic: false)])
    }
}

/// Bridges CADisplayLink's `@objc` selector to the model's per-frame tick on the main actor.
@MainActor
final class DisplayLinkProxy: NSObject {
    weak var model: DemoModel?
    init(model: DemoModel) { self.model = model }
    @objc func step() { model?.tick() }
}
