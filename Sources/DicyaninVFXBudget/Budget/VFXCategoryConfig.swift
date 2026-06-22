import Foundation

// MARK: - VFXCategoryID

/// A caller-defined effect category key (e.g. "muzzleFlash", "bulletHole", "scorchTrail").
/// The package ships no built-in game categories — every category is registered by the caller.
public struct VFXCategoryID: Hashable, Sendable, RawRepresentable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }
}

// MARK: - VFXEvictionPolicy

/// What the budget gate does when a category is already at `maxCount`.
public enum VFXEvictionPolicy: Sendable {
    /// Reject the new spawn — `requestSpawn` returns `nil` and nothing is created. Use for
    /// short-lived bursts where dropping a *new* effect is invisible (muzzle flash, impact,
    /// score popups). Live effects leave via TTL expiry or an explicit `release`.
    case rejectWhenFull

    /// Accept the new spawn and FIFO-evict the OLDEST tracked entity to stay within the cap.
    /// The fresh effect is never the one removed, so nothing pops out of existence mid-life.
    /// Use for persistent surface decals that should accumulate and stay (bullet holes, blood
    /// splats, scorch trails) — the hard cap becomes a ring buffer.
    case evictOldest
}

// MARK: - VFXCategoryConfig

/// Per-category budget rules. Replaces the original game's hard-coded `maxMuzzleFlashes` /
/// `muzzleFlashCooldown` / persistent-ring constants with a value the caller registers.
public struct VFXCategoryConfig: Sendable {
    /// The category this config governs.
    public let id: VFXCategoryID

    /// Maximum number of simultaneously-live effects in this category. Use a large value
    /// (e.g. `.max`) for a pure rate gate with no count cap.
    public let maxCount: Int

    /// Minimum interval, in seconds, between two accepted spawns. `0` disables rate limiting.
    public let cooldown: TimeInterval

    /// How long each effect lives, in seconds, before it is auto-expired (removed + slot freed)
    /// by `update(...)`. `nil` means persistent — the effect is only ever removed by ring-buffer
    /// eviction, an explicit `release`, or `reset`.
    public let ttl: TimeInterval?

    /// Behaviour when the category is already at `maxCount`.
    public let eviction: VFXEvictionPolicy

    public init(
        id: VFXCategoryID,
        maxCount: Int,
        cooldown: TimeInterval = 0,
        ttl: TimeInterval? = nil,
        eviction: VFXEvictionPolicy = .rejectWhenFull
    ) {
        precondition(maxCount >= 1, "maxCount must be >= 1")
        precondition(cooldown >= 0, "cooldown must be >= 0")
        precondition(ttl == nil || ttl! > 0, "ttl, if set, must be > 0")
        self.id = id
        self.maxCount = maxCount
        self.cooldown = cooldown
        self.ttl = ttl
        self.eviction = eviction
    }

    /// Convenience: a short-lived ephemeral effect — capped, rate-limited, auto-expiring,
    /// rejecting new spawns when full (muzzle-flash / impact / score-popup style).
    public static func ephemeral(
        _ id: VFXCategoryID,
        maxCount: Int,
        cooldown: TimeInterval = 0,
        ttl: TimeInterval
    ) -> VFXCategoryConfig {
        VFXCategoryConfig(id: id, maxCount: maxCount, cooldown: cooldown, ttl: ttl,
                          eviction: .rejectWhenFull)
    }

    /// Convenience: a persistent surface-anchored decal — capped, optionally rate-limited, never
    /// auto-expiring, ring-buffer evicting the oldest when full (bullet-hole / blood-splat style).
    public static func persistentDecal(
        _ id: VFXCategoryID,
        maxCount: Int,
        cooldown: TimeInterval = 0
    ) -> VFXCategoryConfig {
        VFXCategoryConfig(id: id, maxCount: maxCount, cooldown: cooldown, ttl: nil,
                          eviction: .evictOldest)
    }
}
