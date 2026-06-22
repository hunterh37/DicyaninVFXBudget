import Foundation
import RealityKit
import ImmersiveTesting          // SystemHarness, TestScene, FrameClock, assertions
@testable import DicyaninVFXBudget

// Shared helpers for the tiered budget tests. Each test builds a `VFXBudgetManager` over a
// `ManualClock` + `FakeSceneAnchors`, then drives it through an ImmersiveTesting `SystemHarness`
// so the budgeter is exercised exactly as it would be on a real per-frame ECS tick — just
// headless on macOS.

@MainActor
struct VFXTestRig {
    let clock: ManualClock
    let anchors: FakeSceneAnchors
    let env: CompositeVFXEnvironment
    let budget: VFXBudgetManager
    let queue: DeferredVFXQueue
    let scene: TestScene
    let harness: SystemHarness

    init(maxPerFrame: Int = 1) {
        let clock = ManualClock()
        let anchors = FakeSceneAnchors()
        let env = CompositeVFXEnvironment(clock: clock, anchors: anchors)
        let budget = VFXBudgetManager(env: env)
        let queue = DeferredVFXQueue(maxPerFrame: maxPerFrame)

        // The scene root adopts the fake decal anchor so decals built through the budgeter show
        // up in the harness's entity graph and are assertable with ImmersiveTesting helpers.
        let scene = TestScene(adopting: anchors.root)
        let harness = SystemHarness(scene: scene)

        self.clock = clock
        self.anchors = anchors
        self.env = env
        self.budget = budget
        self.queue = queue
        self.scene = scene
        self.harness = harness

        // One frame step: advance the budgeter's clock by the frame dt, expire TTLs, drain the
        // deferred queue — i.e. everything the live ECS systems would do per frame.
        harness.registerStep("vfx-tick") { _, dt, _ in
            clock.advance(by: TimeInterval(dt))
            budget.update()
            queue.drain()
        }
    }

    /// Build a trivially-renderable decal entity (a small box) named `name`.
    func makeDecal(_ name: String) -> Entity {
        let e = Entity()
        e.name = name
        e.components.set(ModelComponent(
            mesh: .generateBox(size: 0.02),
            materials: [SimpleMaterial(color: .red, isMetallic: false)]
        ))
        return e
    }
}
