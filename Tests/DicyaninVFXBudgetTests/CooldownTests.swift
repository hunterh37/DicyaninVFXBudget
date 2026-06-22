import XCTest
import RealityKit
import ImmersiveTesting
@testable import DicyaninVFXBudget

@MainActor
final class CooldownTests: XCTestCase {

    // Spawns inside the min interval are rejected; once the interval elapses (driven by ticking
    // the harness, which advances the budgeter's clock), the next spawn is admitted.
    func testCooldownGatesSpawnsWithinInterval() {
        let rig = VFXTestRig()
        let id: VFXCategoryID = "muzzle"
        // 50 ms cooldown, generous cap so only the cooldown can gate.
        rig.budget.register(VFXCategoryConfig(id: id, maxCount: 100, cooldown: 0.05))

        XCTAssertNotNil(rig.budget.requestSpawn(id) { rig.makeDecal("m0") })

        // Immediately again, no time passed → rejected by cooldown.
        XCTAssertNil(rig.budget.requestSpawn(id) { rig.makeDecal("m1") })
        XCTAssertFalse(rig.budget.canSpawn(id))

        // Advance ~2 frames (1/90 s each ≈ 22 ms) — still inside the 50 ms window.
        rig.harness.tick(frames: 2)
        XCTAssertNil(rig.budget.requestSpawn(id) { rig.makeDecal("m2") })

        // Advance enough frames to clear 50 ms total, then it's admitted again.
        rig.harness.tick(frames: 3)   // total ≈ 55 ms
        XCTAssertTrue(rig.budget.canSpawn(id))
        XCTAssertNotNil(rig.budget.requestSpawn(id) { rig.makeDecal("m3") })

        // Only the two admitted muzzle effects exist.
        XCTAssertEqual(rig.budget.liveCount(id), 2)
    }

    func testZeroCooldownNeverRateLimits() {
        let rig = VFXTestRig()
        let id: VFXCategoryID = "free"
        rig.budget.register(VFXCategoryConfig(id: id, maxCount: 1000, cooldown: 0))
        for i in 0..<10 {
            XCTAssertNotNil(rig.budget.requestSpawn(id) { rig.makeDecal("f\(i)") })
        }
        XCTAssertEqual(rig.budget.liveCount(id), 10)
    }
}
