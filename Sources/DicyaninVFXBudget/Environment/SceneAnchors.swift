import RealityKit
import simd

// MARK: - SceneAnchorProviding
//
// Persistent decals (bullet holes, blood splats, scorch marks in the original game) read as
// "real" because they are parented to the reconstructed room mesh and oriented to the surface
// normal, so they stick to YOUR wall/couch. The budgeter must not know how that mesh anchor is
// obtained — on device it comes from a live ARKit scene-reconstruction anchor; headless it is
// just a plain root entity. This protocol is that swap point.
//
// Like the clock seam, the core never calls a `.shared` ARKit/RealityKit singleton: it asks the
// injected provider for a parent entity to attach a decal to.

/// Supplies the parent entity a persistent decal should be attached to for a given surface
/// point, and the orientation that lays the decal flat against that surface.
@MainActor
public protocol SceneAnchorProviding: AnyObject {
    /// The entity a decal placed at `position` (with surface `normal`) should be parented to —
    /// typically the reconstructed mesh anchor covering that point. Return `nil` if no surface
    /// is available there (the decal request is then dropped).
    func decalParent(forSurfaceAt position: SIMD3<Float>, normal: SIMD3<Float>) -> Entity?
}

// MARK: - FakeSceneAnchors

/// Headless stand-in: every decal is parented to one shared root entity, so tests can build,
/// count and assert on the decal graph on macOS without a scanned room. Inspect `root` to see
/// what was attached.
@MainActor
public final class FakeSceneAnchors: SceneAnchorProviding {
    /// The single parent every decal is attached to. Assert against `root.children` in tests.
    public let root: Entity

    public init(root: Entity? = nil) {
        if let root {
            self.root = root
        } else {
            let r = Entity()
            r.name = "vfxDecalRoot"
            self.root = r
        }
    }

    public func decalParent(forSurfaceAt position: SIMD3<Float>, normal: SIMD3<Float>) -> Entity? {
        root
    }
}

// MARK: - Surface orientation helper

/// Returns the rotation that points an entity's local +Z (the usual decal facing axis) along
/// `normal`, so a flat decal lies against the surface it was projected onto. Falls back to
/// identity for a degenerate normal.
@MainActor
public func decalOrientation(towards normal: SIMD3<Float>) -> simd_quatf {
    let n = simd_length(normal)
    guard n > 1e-5 else { return simd_quatf() }
    return simd_quatf(from: SIMD3<Float>(0, 0, 1), to: normal / n)
}
