# Task start distance: `prod` vs `reactmap`

Why a task now opens only at ~20 m where `prod` opened at ~25 m (user report 2026-10-27).
Backlog item 20 ("unrelated changes on the branch"). **Decided and implemented 2026-10-27** — see Decision below.

Source: `city-alert/components/task/TaskStartScreen.tsx` `getTaskLocationState` / `getButtons`
on `prod` and `reactmap` (change introduced in commit `1cb56f4 google maps`);
`constants/gameDefaults.ts` `LOCATION_CHECK_DEFAULTS`.

Both versions use `lastKnownGoodLocation || lastKnownLocation`. `lastKnownGoodLocation` is only
updated when accuracy ≤ 20 m (`accuracyThreshold`), so an accuracy above 20 m is used only if no
good fix has ever been recorded. Neither version checks how old that location is.

## Rules

| | `prod` (before) | `reactmap` (now) |
|---|---|---|
| Task opens when | distance ≤ **20 + accuracy** | distance ≤ **20** |
| Accuracy > 30 m | checked only when the player is "too far"; never blocks opening | always blocks opening (`taskStartMaxAccuracy`) |
| Message when accuracy > 30 m | "GPS accuracy too poor", **no** "I'm here" button | "GPS accuracy too poor" **with** "I'm here" |
| "I'm here" (one high-accuracy fix) | distance ≤ 20 + accuracy + 5 | same |
| Location age checked | no | no |

## Scenarios

| # | Accuracy | Distance | `prod` | `reactmap` |
|---|---|---|---|---|
| 1 | 5 m | 18 m | ✅ opens | ✅ opens |
| 2 | 5 m | 23 m | ✅ opens (limit 25) | ❌ too far + "I'm here" |
| 3 | 5 m | 27 m | ❌ too far + "I'm here" | ❌ too far + "I'm here" |
| 4 | 15 m | 30 m | ✅ opens (limit 35) | ❌ too far + "I'm here" |
| 5 | 20 m | 38 m | ✅ opens (limit 40) | ❌ too far + "I'm here" |
| 6 | 25 m* | 50 m | ❌ too far + "I'm here" (limit 45) | ❌ too far + "I'm here" |
| 7 | 40 m* | 50 m | ✅ opens (limit 60) | ⚠️ GPS too poor + "I'm here" |
| 8 | 40 m* | 70 m | ⚠️ GPS too poor, **no** "I'm here" (player stuck) | ⚠️ GPS too poor + "I'm here" |
| 9 | 8 m (stale good fix) | 25 m | ✅ opens on the stale position | ❌ too far on the stale position |

\* Only when no good fix (≤ 20 m) has been recorded yet.

**Reading**:
- 1–5: `prod` accepts 25–40 m, `reactmap` 20 m. This is the difference noticed at home.
- 7: on `prod` a very poor signal widens the limit to 60 m; `reactmap` refuses and offers "I'm here".
- 8: on `prod` the player is stuck (no "I'm here"); `reactmap` fixed that.
- 9: both can act on an old position, because freshness is not checked.

## Options

1. Keep 20 m (stricter, fairer; the player has to get closer).
2. Restore `20 + accuracy` (as `prod`; lenient, but a poor signal widens the limit).
3. Middle ground: `20 + min(accuracy, 10)`, keep the 30 m accuracy gate. Closest to the UX-first direction in D6.

Related: D6 in `research.md` (location source for gameplay decisions).

## Decision (2026-10-27)

Task opens when **accuracy ≤ 30 m** (`taskStartMaxAccuracy`, unchanged) **and distance ≤ 20 + min(accuracy, 20)**
(`taskStartAccuracyAllowanceMax: 20`, new). Maximum radius 40 m. Worse fixes keep "GPS accuracy too poor" + "I'm here".
"I'm here" unchanged (20 + accuracy + 5).

| # | Accuracy | Distance | Result |
|---|---|---|---|
| 1 | 5 m | 18 m | ✅ opens |
| 2 | 5 m | 23 m | ✅ opens (limit 25) |
| 3 | 5 m | 27 m | ❌ too far |
| 4 | 15 m | 30 m | ✅ opens (limit 35) |
| 5 | 20 m | 38 m | ✅ opens (limit 40) |
| 6 | 25 m | 50 m | ❌ too far (limit 40) |
| 7 | 40 m | 50 m | ⚠️ GPS too poor + "I'm here" |
| 8 | 40 m | 70 m | ⚠️ GPS too poor + "I'm here" |

Code: `utils/locationUtils.ts` `isWithinTaskStartRadius`, used by `components/task/TaskStartScreen.tsx`
`getTaskLocationState`; test `__tests__/unit/utils/taskStartRadius.test.ts`.

**Not changed (open)**: scenario 9, stale good fix — the decision still uses
`lastKnownGoodLocation || lastKnownLocation` with no age check. Proposal: use the newest fix
(`lastKnownLocation`) with its real accuracy, treat it as unknown when older than
`locationStaleThresholdMs` (60 s). Field tests 2026-10-27 looked fine, so deferred.
