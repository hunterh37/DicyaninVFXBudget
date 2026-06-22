import XCTest
import RealityKit
import ImmersiveTesting
@testable import DicyaninVFXBudget

@MainActor
final class DeferredQueueTests: XCTestCase {

    // A burst of enqueued heavy work drains at most maxPerFrame per tick, FIFO, spreading the
    // cost across frames instead of running all on one frame.
    func testQueueDrainsBoundedPerFrameInFIFOOrder() {
        let rig = VFXTestRig(maxPerFrame: 2)
        var order: [Int] = []

        // Enqueue 5 bursts on a single "frame" (e.g. a 5-kill explosion).
        for i in 0..<5 {
            rig.queue.enqueue { order.append(i) }
        }
        XCTAssertEqual(rig.queue.pendingCount, 5)
        XCTAssertTrue(order.isEmpty, "nothing runs until a frame ticks")

        // Frame 1: 2 run.
        rig.harness.tick()
        XCTAssertEqual(order, [0, 1])
        XCTAssertEqual(rig.queue.pendingCount, 3)

        // Frame 2: 2 more.
        rig.harness.tick()
        XCTAssertEqual(order, [0, 1, 2, 3])

        // Frame 3: the last one.
        rig.harness.tick()
        XCTAssertEqual(order, [0, 1, 2, 3, 4])
        XCTAssertEqual(rig.queue.pendingCount, 0)

        // Further frames are no-ops.
        rig.harness.tick(frames: 3)
        XCTAssertEqual(order, [0, 1, 2, 3, 4])
    }

    func testResetDropsPendingWork() {
        let rig = VFXTestRig(maxPerFrame: 1)
        var ran = false
        rig.queue.enqueue { ran = true }
        XCTAssertEqual(rig.queue.pendingCount, 1)

        rig.queue.reset()
        XCTAssertEqual(rig.queue.pendingCount, 0)
        rig.harness.tick(frames: 5)
        XCTAssertFalse(ran, "reset work must never fire")
    }
}
