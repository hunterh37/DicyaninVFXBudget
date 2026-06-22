# DicyaninVFXBudget — visionOS demo app

A runnable visionOS app that links the package and exercises the budgeter live: a control
window with buttons that spawn effects through the budget gate, and an immersive space that
renders them in front of you.

- **Muzzle Flash** — ephemeral category (max 3, 30 ms cooldown, 0.5 s TTL, `.rejectWhenFull`).
  Mash it: spawns are throttled by cooldown and refused at the cap, then auto-expire.
- **Bullet Hole** — persistent decal category (max 12, `.evictOldest`). Keeps stamping; once
  full, the oldest hole is FIFO-evicted so the count holds at 12 and nothing pops mid-life.
- **Burst x8** — enqueues 8 heavy spawns on `DeferredVFXQueue.shared`; they drain a couple per
  frame via `DeferredVFXQueueSystem` instead of all on one frame.
- **Reset** — clears the budgeter and the deferred queue.

The live counts update each frame from a `CADisplayLink` calling `budget.update()` (which is what
expires the TTL effects).

## Run

```bash
cd Example
xcodegen generate
open DicyaninVFXBudgetDemo.xcodeproj
```

Select the `DicyaninVFXBudgetDemo` scheme and an Apple Vision Pro simulator (or device), run,
then tap **Enter Immersive Space**. The project depends on the package via a local path (`..`),
so edits to the library are picked up directly.

Requires [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
