import Foundation
import QuartzCore

// MARK: - ClockProviding
//
// The budgeter's only notion of "now". Cooldowns, TTL expiry and the per-frame VFX drain all
// read time through this seam instead of calling `CACurrentMediaTime()` directly, so the whole
// budgeting layer is drivable headlessly on macOS with a `ManualClock` — no real wall-clock, no
// flakiness. Production injects `SystemClock` (which *does* wrap `CACurrentMediaTime`).
//
// This deliberately mirrors the ImmersiveTesting `SceneEnvironment` provider pattern: depend on
// a protocol, ship a fake, let the app wire the live adapter.

/// A monotonic time source, in seconds.
@MainActor
public protocol ClockProviding: AnyObject {
    /// The current time in seconds. Only differences are meaningful (monotonic, not wall-clock).
    func now() -> TimeInterval
}

// MARK: - SystemClock

/// Production clock backed by `CACurrentMediaTime()` — the same monotonic media timeline the
/// original game budgeter used. This is the *only* place the core touches a platform singleton,
/// and it is injectable, so the manager itself never reaches for it directly.
@MainActor
public final class SystemClock: ClockProviding {
    public init() {}
    public func now() -> TimeInterval { CACurrentMediaTime() }
}

// MARK: - ManualClock

/// Deterministic, hand-advanced clock for headless tests. Pair it with an ImmersiveTesting
/// `SystemHarness`: advance it by the frame `dt` in a registered step, and every cooldown / TTL
/// in the budgeter resolves against simulated time you fully control.
///
/// ```swift
/// let clock = ManualClock()
/// let budget = VFXBudgetManager(env: .fake(clock: clock))
/// clock.advance(by: 0.05)   // 50 ms passed
/// ```
@MainActor
public final class ManualClock: ClockProviding {
    private var time: TimeInterval

    public init(start: TimeInterval = 0) {
        self.time = start
    }

    public func now() -> TimeInterval { time }

    /// Moves simulated time forward. `seconds` must be non-negative (time is monotonic).
    public func advance(by seconds: TimeInterval) {
        precondition(seconds >= 0, "ManualClock cannot move backwards")
        time += seconds
    }

    /// Resets simulated time to `start`.
    public func reset(to start: TimeInterval = 0) {
        time = start
    }
}
