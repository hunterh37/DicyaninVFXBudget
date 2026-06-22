import Foundation

// MARK: - DeferredVFXQueue
//
// A FIFO of pending spawn closures drained at a bounded rate, one batch per ECS frame. Extracted
// from ZombieShooter's `DeferredVFXQueue`, with the game-specific "death blood burst" wording
// generalized to any heavy VFX work.
//
// The problem it solves: the most expensive visual work (ragdoll rebuilds, particle fan-outs,
// scene raycasts) is fine one at a time, but a multi-event frame (an explosion, a killstreak
// chain, a boss AoE) lands every burst's full cost on a SINGLE tick and blows the 90 Hz frame
// budget. The original game spread this with `Task { try? await Task.sleep(...) }` per effect —
// unbounded tasks racing the render loop. This queue replaces that: gameplay state stays
// synchronous in the caller, but the heavy *visual* closure is enqueued and drained at most
// `maxPerFrame` per frame, FIFO, amortizing a 10-event burst into a handful of calm frames
// instead of one stall. Draining happens on the ECS tick (see `DeferredVFXQueueSystem`), not via
// detached `Task.sleep`.

@MainActor
public final class DeferredVFXQueue {

    /// Shared instance used by the `DeferredVFXQueueSystem` ECS system. App code that registers
    /// the system enqueues onto this; tests can use their own instance instead.
    public static let shared = DeferredVFXQueue()

    private var pending: [@MainActor () -> Void] = []

    /// Maximum number of queued closures executed per `drain()` (i.e. per frame). Keep this low
    /// (1–2) so a burst spreads across frames rather than stacking on one.
    public var maxPerFrame: Int

    public init(maxPerFrame: Int = 1) {
        precondition(maxPerFrame >= 1, "maxPerFrame must be >= 1")
        self.maxPerFrame = maxPerFrame
    }

    /// Number of closures still waiting to run.
    public var pendingCount: Int { pending.count }

    /// Enqueue heavy VFX work. It runs on the main actor in a later frame, in FIFO order.
    public func enqueue(_ work: @escaping @MainActor () -> Void) {
        pending.append(work)
    }

    /// Pop and run up to `maxPerFrame` closures. Call once per frame (from the ECS system or a
    /// harness step). Returns how many ran this frame.
    @discardableResult
    public func drain() -> Int {
        var ran = 0
        while ran < maxPerFrame, !pending.isEmpty {
            pending.removeFirst()()
            ran += 1
        }
        return ran
    }

    /// Drop all pending work (scene teardown / reset) so stale closures never fire into a
    /// torn-down scene.
    public func reset() {
        pending.removeAll()
    }
}
