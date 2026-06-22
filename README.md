# DicyaninVFXBudget

A per-frame **VFX budgeting layer** for high-load visionOS scenes. It keeps a 90 Hz frame budget
intact when many effects are on screen at once by capping live effect counts, rate-limiting
spawns, and FIFO ring-buffer evicting the oldest effect when a cap is exceeded — so effects never
pop out of existence mid-life.

Extracted and generalized from a shipping Apple Vision Pro game's VFX budgeter. The hard-coded
game categories are gone; you register your own.

## Why this matters for the Vision Pro frame budget

The headset renders at **90 Hz**, so the whole-frame time budget is about **11 ms**. The most
expensive visual work — ragdoll rebuilds, particle fan-outs, scene-mesh raycasts, surface decals
— is fine one at a time, but a multi-event frame (an explosion, a killstreak chain, a boss AoE)
can land *every* burst's full cost on a single tick and drop frames. Three strategies hold the
line:

- **Count cap** — at most `maxCount` simultaneously-live effects per category. Bounds total
  entity count regardless of event rate.
- **Cooldown gate** — at most one accepted spawn per `cooldown` window per category. Stops a
  whole pack stamping effects on the same frame.
- **FIFO ring buffer** — for persistent effects, hitting the cap evicts the **oldest** entity
  instead of refusing the **newest**. Fresh effects always appear; the cap becomes a sliding
  window. This is what lets persistent surface decals (bullet holes, blood, scorch marks)
  accumulate and *stick* to your real wall/couch without unbounded growth.

Plus a **deferred spawn queue** that drains heavy work at a bounded rate on the ECS tick — instead
of one detached `Task.sleep` per effect racing the render loop — so a 10-event burst amortizes
into a handful of calm frames.

## Architecture

The package mirrors the layering of
[ImmersiveTesting](https://github.com/hunterh37/ImmersiveTesting):

- **One XCTest-free runtime library** (`DicyaninVFXBudget`) you link directly into the app — the
  budget manager, deferred queue + ECS system, category config, and the provider protocols/fakes.
- **Dependencies injected through a `SceneEnvironment`-style seam** (`VFXEnvironment`): a
  `ClockProviding` (for `CACurrentMediaTime`) and a `SceneAnchorProviding` (for parenting decals
  to a mesh anchor). The core **never** calls a `.shared` ARKit/RealityKit singleton, so it is
  fully drivable headless on macOS with `ManualClock` + `FakeSceneAnchors`.
- **The entity graph is constructible on macOS**, so it renders and asserts without a headset.
- Everything is `@MainActor`, matching RealityKit system ticks.

```
VFXEnvironment ─┬─ ClockProviding        (SystemClock | ManualClock)
                └─ SceneAnchorProviding  (live mesh anchor | FakeSceneAnchors)
        │
        ▼
VFXBudgetManager ── register(VFXCategoryConfig) ── requestSpawn / requestDecal / update / reset
DeferredVFXQueue ── enqueue ── drain (per frame, via DeferredVFXQueueSystem)
```

### Category config

Each category supplies its own rules:

| Field      | Meaning                                                              |
|------------|---------------------------------------------------------------------|
| `maxCount` | max simultaneously-live effects                                     |
| `cooldown` | min seconds between accepted spawns (`0` = no rate limit)           |
| `ttl`      | seconds before auto-expiry; `nil` = **persistent**                  |
| `eviction` | `.rejectWhenFull` (drop new) or `.evictOldest` (FIFO ring buffer)   |

## Usage

Register two categories — one ephemeral with a TTL, one persistent surface decal — and request
spawns through the budget gate:

```swift
import DicyaninVFXBudget

// Production environment: real clock + your live scene-reconstruction anchor adapter.
let budget = VFXBudgetManager(
    env: CompositeVFXEnvironment(
        clock: SystemClock(),
        anchors: LiveMeshAnchors()   // your SceneAnchorProviding over the scanned room
    )
)

let muzzleFlash: VFXCategoryID = "muzzleFlash"
let bulletHole:  VFXCategoryID = "bulletHole"

// Ephemeral: capped at 3, 30 ms cooldown, auto-expires after 0.12 s, drops new when full.
budget.register(.ephemeral(muzzleFlash, maxCount: 3, cooldown: 0.03, ttl: 0.12))

// Persistent decal: capped at 40, ring-buffer evicts the oldest, never auto-expires.
budget.register(.persistentDecal(bulletHole, maxCount: 40))

// On fire: the gate decides whether to build the effect at all (no wasted construction).
budget.requestSpawn(muzzleFlash) {
    makeMuzzleFlashEntity()          // only called if admitted
}

// On hit: a persistent decal anchored + oriented to the surface; oldest evicted past the cap.
budget.requestDecal(bulletHole, at: hitPoint, normal: surfaceNormal) {
    makeBulletHoleEntity()
}

// Heavy work that shouldn't all land on one frame:
DeferredVFXQueue.shared.enqueue { spawnRagdollAndGore(at: deathPoint) }
```

Drive the lifecycle per frame from RealityKit:

```swift
// Once, at startup — drains DeferredVFXQueue.shared on each ECS tick:
DeferredVFXQueueSystem.registerSystem()

// Each frame (e.g. from your own System), expire TTL effects:
budget.update()

// On scene teardown / game reset:
budget.reset()
DeferredVFXQueue.shared.reset()
```

## Testing

Tests depend on the **ImmersiveTesting** package and drive the budgeter headlessly with its
`SystemHarness` / `FrameClock` and scene-state assertions. A `ManualClock` is advanced by the
frame `dt` inside a registered harness step, so cooldowns and TTLs resolve against fully
controlled simulated time. Coverage is tiered:

- **Cap enforcement** — the Nth+1 spawn evicts the oldest (count stays ≤ max); `.rejectWhenFull`
  refuses new spawns until a slot frees.
- **Cooldown gating** — spawns inside the min interval are rejected; admitted after it elapses.
- **TTL vs persistent** — TTL effects auto-expire on tick; persistent decals survive indefinitely.
- **Deferred-queue drain** — a burst drains `maxPerFrame` per tick, FIFO, across frames.

```bash
swift build
swift test
```

CI builds and tests on macOS (no simulator) via `.github/workflows/ci.yml`.
