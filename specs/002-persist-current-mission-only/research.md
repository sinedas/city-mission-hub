# Research: Persist Only the Current Mission in Game State

**Feature**: `specs/002-persist-current-mission-only/spec.md`
**Date**: 2026-10-20
**Code base**: `city-alert` branch `prod` (`7134a26`). Line numbers below refer to that commit. The working branch `001_smooth_navigation` (spec 003) changes `store/useGameStore.ts` only inside `updateLocationFromGPS` / `requestLocation`, so the two features do not overlap in code.
**Source**: Manual code inspection (`git show prod:<file>`, `git grep … prod`). No MCP or web sources were needed: the change uses only Zustand 4.5 `persist` and AsyncStorage, which the store already uses.

---

## R1. What is saved today, and how often

**Finding**
- `store/useGameStore.ts:2168-2222`: `persist(…, { name: 'game-store', storage: createJSONStorage(() => AsyncStorage), partialize })`.
- Zustand `persist` runs `partialize` → `JSON.stringify` → `AsyncStorage.setItem('game-store', …)` after **every** `set()`, whatever field changed.
- `partialize` includes `cachedChallenges` (`:2213`) and `cachedTasks` (`:2214`), i.e. every active mission's tasks. The spec measured ~330 KB + ~27 KB.
- The most frequent `set()` while walking is `updateLocationFromGPS` (`:2055`), throttled to `LOCATION_CHECK_DEFAULTS.locationUpdateThrottle` = 2000 ms. The shrinking circle, task timers and progress add more.
- No `version` / `migrate` options are set. The default shallow merge applies on load: `{ ...initialState, ...persistedState }`.

**Consequence**: the cost per save is proportional to the size of the saved blob, and the number of saves is proportional to the GPS rate. Lowering the GPS throttle to 900 ms, which is planned to ship together with this feature, doubles the number of saves. This feature makes each save small enough that the doubling is cheaper than today's rate.

## R2. Who reads `cachedTasks` / `cachedChallenges`

`git grep` over `prod` (excluding tests and Storybook):

| Reader | Uses | Needs other missions? |
|---|---|---|
| Game screens: `app/index.tsx:80`, `components/GlobalMapView.tsx:46`, `app/task/[id].tsx`, `app/hint/[taskId].tsx`, `app/reward/[taskId].tsx`, `hooks/usePhotoValidationAutoResume.ts:60` | `cachedTasks[currentChallenge]` | No |
| Store game logic: `useGameStore.ts:203, 482, 533, 603, 693, 729-740, 795, 935, 1230, 1453, 1570, 1775` | `cachedTasks[currentChallenge]` or `[challengeCode]` of the running game | No |
| Rehydration: `useGameStore.ts:2276` | `cachedTasks[currentChallenge]` | No |
| Mission list `app/challenges/index.tsx:44, 131, 155, 459` | `cachedChallenges` | **Yes** |
| Mission detail `app/challenge/[id].tsx:89-132` | `cachedChallenges`, `cachedTasks[code]` of the opened mission | **Yes** (before start) |
| `before-team-name`, `end-intro`, `utils/endPageNavigation.ts:12`, `utils/teamNameIntroNavigation.ts:9`, `utils/gameStatsHelpers.ts:82` | `cachedChallenges.find(code)`, used as a fallback when `challengeData` is not the current mission | Current mission's meta only |
| `triggerContentPrefetch` `useGameStore.ts:1628` | `cachedChallenges.find(code)` for image folder / endPage image | Current mission's meta only |
| History and race: `GamesHistoryView.tsx:42`, `RacesHistoryView.tsx:43`, `RaceCodeCard.tsx:167`, `app/race/code/[raceCode].tsx:16`, `app/race/create/[challengeCode].tsx:31` | `cachedChallenges.find(code)` for titles | **Yes** |
| `utils/commitMissionStart.ts:57` | `cachedTasks[challengeCode]` at mission start | The mission being started |

**Consequence**: during a game only the current mission is read, plus its meta, which is persisted as `challengeData`. Everything that needs other missions (list, detail, history, race) is reached after the game, or with no game running. FR-005 must therefore have the other missions in memory by the time the player can leave the game. Filling them in right after hydration satisfies that.

## R3. Where content comes from at startup

- `app/index.tsx:252-307`: after the OTA check, if `isGameActive || gameStatus === 'PAUSED'`, sync is **skipped** (`:258`). Otherwise `performSync()` runs once per session. On failure, `performSync` itself falls back to `loadCachedData()` (`useGameStore.ts:1728`).
- `performSync` / `loadCachedData` (`useGameStore.ts:1669-1762`) **replace** `cachedChallenges` and `cachedTasks` wholesale.
- The sync copy is in `services/dataSync.ts`: AsyncStorage keys `cached_challenges`, `cached_tasks` and `last_sync_time`, written by `saveCachedData` at the end of every successful sync (`:416-433`). `loadCachedData()` (`:367-391`) returns `null` if any of the three keys is missing.
- No other code calls `performSync` or `loadCachedData` (grep). Nothing writes `cachedTasks` during a game, so the game-start snapshot (FR-004) is simply whatever was in memory when the game started.
- There is no hydration gate (`hasHydrated` / `onFinishHydration` are not used). AsyncStorage hydration finishes long before the OTA check ends, so `isGameActive` is already correct when the sync effect runs. That ordering is unchanged by this feature.

## R4. Decision: shrink the saved state in `partialize`

**Decision**: replace the two lines in `partialize` with:
- `cachedTasks`: `{ [currentChallenge]: cachedTasks[currentChallenge] }` when the current mission has tasks in memory, else `{}` (FR-001, TC-1, TC-2).
- `cachedChallenges`: **not saved** (FR-002). `challengeData` (current mission meta) stays saved as today.

The logic moves into a pure, exported function `selectPersistedMissionContent(state)` in a new `utils/gameStatePersistence.ts`, so it can be unit-tested without loading the store.

**Rationale**: the smallest change that bounds the blob. No reader during a game needs more (R2). The rehydration code at `:2276` already reads exactly `cachedTasks[currentChallenge]`.

**Alternatives considered**
- *Separate persisted store for content*: more moving parts, and it still needs the same restore logic.
- *Custom `merge` instead of a post-hydration fill-in*: `merge` is synchronous and cannot read the sync copy from AsyncStorage.
- *Debounce writes*: out of scope (spec Clarification R1-Q4).

## R5. Decision: fill in from the sync copy right after hydration, without overwriting

**Decision**: add a store action `restoreFromSyncCopy()`. `onRehydrateStorage` calls it once after **every** hydration, in the same deferred `setTimeout(…, 0)` style the callback already uses. It reads the sync copy with the existing `services/dataSync.loadCachedData()` and merges it through the pure function `fillFromSyncCopy(state, copy)`:
- `cachedChallenges`: taken from the copy **only if** the in-memory list is empty.
- `cachedTasks`: for each mission in the copy, added **only if** that mission has no tasks in memory. The current mission's restored tasks are never replaced (FR-004, FR-005, TC-5).
- `challengeData` and `lastSyncTime` are not touched.

It runs on every startup, not only mid-game, for these reasons:
- **FR-008 / TC-7.** Today the mission list is available from the saved blob the moment the store hydrates. After FR-002 it would be empty until `performSync` finishes, and sync only starts after the OTA check. The early fill-in keeps the list available as soon as before. The cost is the same AsyncStorage read and parse that hydration pays today for the same data inside the blob, so the startup cost does not grow.
- **Safety.** "Fill only what is missing" never overwrites fresher data. If `performSync` finishes first, the store already holds the same content the copy was just written with, so nothing is added.

**Rationale**: one small action at one call site. It does not depend on which screen mounts first, and it reuses the existing copy reader.

**Alternatives considered**
- *Call `loadCachedData()` in the "sync skipped" branch of `app/index.tsx`*: rejected. `loadCachedData` replaces `cachedTasks` wholesale and would overwrite the game-start snapshot with newer content (breaks FR-004 / TC-5). It also leaves the non-game startup with an empty list until sync (breaks FR-008).
- *Fill in only when a game is active/paused*: rejected for the FR-008 reason above.

## R6. Decision: missing sync copy (FR-009)

**Decision**:
- If `loadCachedData()` returns `null` or throws, `restoreFromSyncCopy` sets a non-persisted flag `_syncCopyMissing: true` and logs a warning.
- `app/challenges/index.tsx` gets one effect: when `cachedChallenges.length === 0 && _syncCopyMissing && !isSyncing`, call `performSync()`, at most once per mount (a ref guard, so an offline failure does not retrigger it in a loop). The screen already shows the loading state while `isSyncing` (`:420`), so the "no available missions" state is not shown while the sync runs.
- Without a game, the normal startup sync runs anyway, so the effect only matters after a resumed game.

**Rationale**: the mission list is the first screen that needs other missions after a game (spec Workflow step 5). Triggering the sync there covers every route that leads to it. FR-007 holds: no sync is added when the copy exists.

**Alternatives considered**
- *Sync inside `resetGame` / game end*: the game can end through several paths (completion, timeout, give-up, race end). The mission list is the single place they all lead to.

## R7. Decision: dev-only size log (FR-011)

**Decision**: wrap the storage passed to `createJSONStorage` with `createSizeLoggingStorage(AsyncStorage)` from `utils/gameStatePersistence.ts`. Its `setItem(name, value)` logs `value.length` (as KB) at DEBUG level when `__DEV__`, then delegates. `getItem` and `removeItem` delegate unchanged. In production it returns `AsyncStorage` itself, so no wrapper exists and nothing extra is logged.

**Rationale**: `createJSONStorage` passes the already-stringified value to `setItem`, so measuring costs nothing extra. Logging goes through the namespaced logger (constitution 1.3).

## R8. Decision: upgrade from the previous version (FR-010, TC-9)

**Decision**: no `version` / `migrate`. An old blob still contains all missions and the list. The default shallow merge loads them into memory, so the game resumes exactly as today. The fill-in adds nothing because nothing is missing. The next `set()` saves through the new `partialize`, which shrinks the blob.

**Rationale**: the old shape is a superset of the new one, so no transformation is needed. Adding `version` would force a `migrate` function for no benefit.

## R9. Decision: how the feature is tested

- **Unit** (`__tests__/unit/utils/gameStatePersistence.test.ts`): `selectPersistedMissionContent` (TC-1, TC-2, mission switch, cleared mission), `fillFromSyncCopy` (fill-in, snapshot preserved, empty copy, old blob), and the size-logging storage (dev on/off).
- **Integration** (`__tests__/integration/gameStatePersistence.test.ts`): the **real** `useGameStore` over an in-memory AsyncStorage mock. "Kill and reopen" means dropping the store, which needs `globalThis.__GAME_STORE__` removed and `vi.resetModules()`, then importing it again so it hydrates from the same storage. Covered:
  - TC-1/2 by inspecting the stored `game-store` JSON;
  - TC-3/4 by checking the restored tasks, `_taskDistancesToCenter` and that location tracking was started (mocked);
  - TC-5 by a sync copy containing a changed mission A;
  - TC-6 by other missions being present after restore;
  - TC-9 with an old-format blob;
  - FR-009 by a missing copy setting the flag.

  A short **feasibility spike** comes first, because the store imports many native modules. If the real store cannot be loaded, the fallback is a minimal Zustand store built from the same exported `partialize` pieces and `fillFromSyncCopy`.
- **E2E**: the project has no device E2E runner (no Detox or Maestro). The end-to-end journey "play → kill → reopen → finish → start another mission" is covered by:
  - (a) an integration test that runs it across two store instances plus the real `services/dataSync.loadCachedData` (`__tests__/e2e/missionRestartJourney.test.ts`). Only native storage is faked;
  - (b) the manual device checks in [quickstart.md](./quickstart.md) (DoD: TC-3, TC-4, TC-6 on Android).

  This is the closest automated E2E available. It is stated explicitly here and does not mean any test type is skipped.
- **Screen check** (TC-7, TC-8): a unit test of `app/challenges/index.tsx` with a mocked store: list empty + `_syncCopyMissing` + not syncing → `performSync` called and the empty state is not rendered.

## R10. Companion change in the same release (not part of this spec)

The release that ships this feature also lowers `LOCATION_CHECK_DEFAULTS.locationUpdateThrottle` and `WEBVIEW_DEFAULTS.locationUpdateInterval` from 2000 to 900 ms, so that the old map dot updates about once per second. With fixes arriving ~1000 ms ± jitter, 900 avoids dropping every other fix. It doubles the number of saves (R1), which is why this feature should land first or in the same release. It is a separate two-line commit and is listed in the plan as a companion task, not as an FR of this spec.
