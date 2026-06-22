import XCTest
import RealityKit
import ImmersiveTesting
@testable import DicyaninVFXBudget

@MainActor
final class TTLTests: XCTestCase {

    // TTL category: effects auto-expire (removed + slot freed) once their age exceeds the TTL,
    // driven purely by ticking frames through the harness.
    func testTTLExpiresEffectsAfterLifetime() {
        let rig = VFXTestRig()
        let id: VFXCategoryID = "impact"
        // 0.1 s TTL, no cooldown.
        rig.budget.register(.ephemeral(id, maxCount: 50, cooldown: 0, ttl: 0.1))

        let e = rig.budget.requestSpawn(id) {
            let d = rig.makeDecal("impact_0")
            rig.anchors.root.addChild(d)   // parent so expiry detaches it from a real graph
            return d
        }
        XCTAssertNotNil(e)
        XCTAssertEqual(rig.budget.liveCount(id), 1)
        XCTAssertEntityExists(rig.anchors.root, named: "impact_0")

        // ~5 frames ≈ 55 ms: still alive.
        rig.harness.tick(frames: 5)
        XCTAssertEqual(rig.budget.liveCount(id), 1)

        // Past 0.1 s total: expired and detached.
        rig.harness.tick(frames: 6)   // total ≈ 122 ms
        XCTAssertEqual(rig.budget.liveCount(id), 0)
        XCTAssertNoEntity(rig.anchors.root, named: "impact_0")
        XCTAssertNil(e?.parent)
    }

    // Persistent category (ttl == nil) is never expired by update(): it only leaves via
    // ring-buffer eviction or reset. This is the bullet-hole "stick forever" guarantee.
    func testPersistentDecalSurvivesManyFrames() {
        let rig = VFXTestRig()
        let id: VFXCategoryID = "hole"
        rig.budget.register(.persistentDecal(id, maxCount: 10))

        _ = rig.budget.requestDecal(id, at: [0, 0, 0], normal: [0, 0, 1]) {
            rig.makeDecal("hole_0")
        }
        XCTAssertEqual(rig.budget.liveCount(id), 1)

        rig.harness.tick(frames: 600)   // ~6.6 s of simulated time
        XCTAssertEqual(rig.budget.liveCount(id), 1, "persistent decal must not expire")
        XCTAssertEntityExists(rig.anchors.root, named: "hole_0")
    }

    func testResetClearsLiveEffects() {
        let rig = VFXTestRig()
        let id: VFXCategoryID = "hole"
        rig.budget.register(.persistentDecal(id, maxCount: 10))
        for i in 0..<4 {
            _ = rig.budget.requestDecal(id, at: [Float(i), 0, 0], normal: [0, 0, 1]) {
                rig.makeDecal("hole_\(i)")
            }
        }
        XCTAssertEqual(rig.budget.liveCount(id), 4)
        XCTAssertChildCount(rig.anchors.root, 4)

        rig.budget.reset()
        XCTAssertEqual(rig.budget.liveCount(id), 0)
        XCTAssertChildCount(rig.anchors.root, 0)
    }
}
