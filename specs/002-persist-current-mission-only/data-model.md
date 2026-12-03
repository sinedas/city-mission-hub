# Data Model: Persist Only the Current Mission in Game State

**Feature**: `specs/002-persist-current-mission-only/spec.md` | **Research**: [research.md](./research.md)

No database, API or schema changes. The model below covers the client-side state shapes that change.

---

## 1. Saved game state (`AsyncStorage` key `game-store`)

Written by Zustand `persist` after every `set()`. The shape is `{ state: <partialize result>, version: 0 }`.

| Field | Before | After | Rule |
|---|---|---|---|
| `cachedTasks` | `Record<missionCode, Task[]>` for **all** active missions | `{ [currentChallenge]: Task[] }`, or `{}` | Contains the current mission's tasks only if `currentChallenge` is set and has tasks in memory (FR-001) |
| `cachedChallenges` | `Challenge[]` (all missions) | **absent** | Not saved (FR-002) |
| `challengeData` | current mission meta | unchanged | Still saved (FR-002) |
| `currentChallenge`, progress fields, `lastSyncTime`, … | — | unchanged | — |

**Size bound (NFR-001)**: blob ≈ one mission's tasks (4–28 KB today) + progress. It does not depend on the number of missions in the catalogue.

**Old-format blob (FR-010)**: may still contain all missions and `cachedChallenges`. It is accepted as is by the default shallow merge and replaced on the next save.

## 2. In-memory store fields

| Field | Persisted | Change |
|---|---|---|
| `cachedTasks` | partially (see §1) | After hydration, filled in from the sync copy (§4) |
| `cachedChallenges` | no (new) | Starts `[]` and is filled in from the sync copy after hydration, then replaced by `performSync` as today |
| `_syncCopyMissing` | no (new, internal) | `true` if the post-hydration fill-in found no readable sync copy (FR-009); reset to `false` by a successful `performSync` |

## 3. Sync copy (unchanged)

AsyncStorage keys `cached_challenges`, `cached_tasks` and `last_sync_time`, written by `services/dataSync.saveCachedData` after every successful sync and read by `services/dataSync.loadCachedData()`. It is `null` if any key is missing. This feature only reads it.

## 4. Merge rule: `fillFromSyncCopy(state, copy)`

Input: `state = { cachedChallenges, cachedTasks }` from memory after hydration, and `copy = { challenges, tasks } | null`.

```
if copy is null → no change (caller sets _syncCopyMissing = true)
cachedChallenges' = state.cachedChallenges.length > 0 ? state.cachedChallenges : copy.challenges
cachedTasks'      = { ...copy.tasks restricted to codes where state.cachedTasks[code] is missing or empty,
                      ...state.cachedTasks }
```

Invariants:
- A mission's tasks already in memory are never replaced. This preserves the game-start snapshot (FR-004, TC-5).
- The result is a superset of the input. Calling the merge twice gives the same result as calling it once.
- If nothing is missing, the function returns the original references, and the caller does not call `set()`. This avoids an extra save.

## 5. State transitions of the saved content

```
no mission selected  ──setCurrentChallenge(A)──▶  saved: { A: tasks }
saved: { A }         ──setCurrentChallenge(B)──▶  saved: { B: tasks }      (switch without playing)
saved: { A }         ──resetGame()──────────────▶  saved: {}               (currentChallenge = null)
game A ACTIVE/PAUSED ──kill + reopen───────────▶  memory: { A (snapshot) } → fill-in → { A (snapshot), B…, C… }
old blob (all)       ──first load───────────────▶  memory: all → next set() → saved: { current }
```
