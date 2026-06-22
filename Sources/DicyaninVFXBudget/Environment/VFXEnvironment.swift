import RealityKit

// MARK: - VFXEnvironment
//
// The dependency-injection container handed to the budget manager, in the spirit of
// ImmersiveTesting's `SceneEnvironment`. It bundles the two runtime services the budgeter needs
// — a clock (for cooldowns / TTL / frame pacing) and a scene-anchor provider (for parenting
// persistent decals) — so the manager has one swap point per service and never reaches for a
// `.shared` ARKit/RealityKit singleton itself.
//
// Production wires `SystemClock` + a live scene-reconstruction anchor adapter; tests and the
// headless harness pass a `ManualClock` + `FakeSceneAnchors`.

@MainActor
public protocol VFXEnvironment {
    var clock: any ClockProviding { get }
    var anchors: any SceneAnchorProviding { get }
}

// MARK: - CompositeVFXEnvironment

/// The concrete, swap-anything environment. Both providers default to their headless fake, so
/// `CompositeVFXEnvironment()` is a fully deterministic world; pass live adapters in the app.
@MainActor
public final class CompositeVFXEnvironment: VFXEnvironment {
    public let clock: any ClockProviding
    public let anchors: any SceneAnchorProviding

    public init(
        clock: any ClockProviding = SystemClock(),
        anchors: any SceneAnchorProviding = FakeSceneAnchors()
    ) {
        self.clock = clock
        self.anchors = anchors
    }
}

public extension VFXEnvironment where Self == CompositeVFXEnvironment {
    /// A fully deterministic environment (manual clock + fake anchors). Override either inline.
    static func fake(
        clock: any ClockProviding = ManualClock(),
        anchors: any SceneAnchorProviding = FakeSceneAnchors()
    ) -> CompositeVFXEnvironment {
        CompositeVFXEnvironment(clock: clock, anchors: anchors)
    }
}
