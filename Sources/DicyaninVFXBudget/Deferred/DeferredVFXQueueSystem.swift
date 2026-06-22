import Foundation
import RealityKit

// MARK: - DeferredVFXQueueSystem
//
// Ticks `DeferredVFXQueue.shared` once per frame so queued heavy VFX drain at a bounded rate
// regardless of how many events fired on a single frame. Register it with RealityKit at app
// startup:
//
//     DeferredVFXQueueSystem.registerSystem()
//
// Headless tests don't need this System (there is no live `Scene`); they call `queue.drain()`
// directly from a harness step instead — see the package tests. The heavy lifting therefore
// lives in `DeferredVFXQueue`, and this type is just the thin ECS adapter, mirroring the
// "extract logic into a callable method, delegate from `System.update`" pattern ImmersiveTesting
// recommends (since `SceneUpdateContext` can't be constructed in a test).

public final class DeferredVFXQueueSystem: System {
    public required init(scene: RealityKit.Scene) {}

    public func update(context: SceneUpdateContext) {
        // RealityKit systems update on the main thread; the queue is @MainActor-isolated.
        MainActor.assumeIsolated {
            DeferredVFXQueue.shared.drain()
        }
    }
}
