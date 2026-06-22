import XCTest
import RealityKit
import ImmersiveTesting
@testable import DicyaninVFXBudget

@MainActor
final class CapEnforcementTests: XCTestCase {

    // .evictOldest: the Nth+1 spawn is admitted but FIFO-evicts the oldest, so the live count
    // never exceeds max and the FRESH effect is never the one removed.
    func testEvictOldestKeepsCountAtMaxAndDropsOldest() {
        let rig = VFXTestRig()
        let id: VFXCategoryID = "decal"
        rig.budget.register(.persistentDecal(id, maxCount: 3))

        var made: [Entity] = []
        for i in 0..<5 {
            let e = rig.budget.requestDecal(id, at: [Float(i), 0, 0], normal: [0, 0, 1]) {
                rig.makeDecal("decal_\(i)")
            }
            made.append(e!)   // evictOldest always admits
        }

        // Count pinned at the cap.
        XCTAssertEqual(rig.budget.liveCount(id), 3)
        XCTAssertChildCount(rig.anchors.root, 3)

        // Oldest two (decal_0, decal_1) evicted; newest three remain and are still parented.
        XCTAssertNoEntity(rig.anchors.root, named: "decal_0")
        XCTAssertNoEntity(rig.anchors.root, named: "decal_1")
        XCTAssertEntityExists(rig.anchors.root, named: "decal_2")
        XCTAssertEntityExists(rig.anchors.root, named: "decal_4")
        XCTAssertNil(made[0].parent, "evicted decal must be detached from the scene")
        XCTAssertNotNil(made[4].parent, "freshest decal must remain attached")
    }

    // .rejectWhenFull: once at cap, new spawns are refused (makeEntity never runs) until a slot
    // frees. Releasing one admits the next.
    func testRejectWhenFullRefusesNewUntilSlotFrees() {
        let rig = VFXTestRig()
        let id: VFXCategoryID = "flash"
        rig.budget.register(VFXCategoryConfig(id: id, maxCount: 2, eviction: .rejectWhenFull))

        let a = rig.budget.requestSpawn(id) { rig.makeDecal("a") }
        _ = rig.budget.requestSpawn(id) { rig.makeDecal("b") }
        XCTAssertEqual(rig.budget.liveCount(id), 2)

        var thirdBuilt = false
        let c = rig.budget.requestSpawn(id) { thirdBuilt = true; return rig.makeDecal("c") }
        XCTAssertNil(c, "spawn at cap must be refused")
        XCTAssertFalse(thirdBuilt, "makeEntity must not run for a refused spawn")

        // Free a slot, then a new spawn is admitted.
        rig.budget.release(a!, in: id)
        XCTAssertEqual(rig.budget.liveCount(id), 1)
        let d = rig.budget.requestSpawn(id) { rig.makeDecal("d") }
        XCTAssertNotNil(d)
        XCTAssertEqual(rig.budget.liveCount(id), 2)
    }
}
