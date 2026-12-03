# Tasks: Persist Only the Current Mission in Game State

**Input**: Design documents from `city-mission-hub/specs/002-persist-current-mission-only/` (spec.md, plan.md, research.md, data-model.md, contracts/game-state-persistence.md, quickstart.md)
**Prerequisites**: plan.md (required), spec.md (required)

## Format: `- [ ] [ID] [STREAM] [P?] [Story?] Description {traceability}`
- **[STREAM]**: work stream from plan.md: `[UI]` store, util and screen code in `city-alert`; `[TEST]` tests and test infrastructure.
- **[P]**: can run in parallel (different file, no dependency on an incomplete task).
- **[USn]**: user-story increment (see below). Setup, Foundational and Polish tasks carry no story label.
- **Code base**: `/Users/dslavec1/citiy-alert-project/city-alert`, on a branch created **from `prod` (`7134a26`)** by the user. All code paths below are relative to it. Line numbers refer to `prod`.
- **Tests are written, not executed, by the implementer.** The user runs them (project convention). Every test task must leave the suite runnable with pristine output.

## User-story increments

The spec has one primary user story. Its workflow is split into increments. Shrinking the saved state and restoring from the sync copy **must ship together**: shrinking alone would empty the mission list until sync finishes and lose other missions after a mid-game restart. They therefore form one increment.

| Story | Increment | Spec coverage |
|-------|-----------|---------------|
| **US1** (P1, MVP) | Saved state holds one mission; after hydration, the other missions and the list are filled in from the sync copy without touching the snapshot | FR-001–FR-006, FR-008, FR-010; TC-1–TC-9; NFR-001, NFR-002 |
| **US2** (P2) | Missing sync copy after a resumed game → one normal sync from the mission list; no other extra sync | FR-007, FR-009; edge case "sync copy missing" |
| **US3** (P3) | Dev-only saved-size log | FR-011; TC-10 |

## Path Conventions
- `utils/gameStatePersistence.ts`: new pure helpers (no React/Expo imports).
- `store/useGameStore.ts`, `types/gameTypes.ts`, `app/challenges/index.tsx`: edits.
- Tests: `__tests__/unit/…`, `__tests__/integration/…`, `__tests__/e2e/…`; shared helper `__tests__/helpers/memoryAsyncStorage.ts`.

## Approvals recorded (CLAUDE.md "Ask first")
- No new dependencies and no shared-component change. `useGameStore` is edited only within this feature's scope (plan → Implementation Conflicts).

---

## Phase 1: Setup

- [X] T001 [UI] **Implementation-conflict check** on the `prod` branch: `git grep -n "cachedTasks\|cachedChallenges\|loadCachedData\|performSync" prod`. Confirm the reader list matches research R2 and that nothing outside `performSync` / `loadCachedData` writes `cachedTasks` / `cachedChallenges` as a whole. Confirm that `.storybook/` sets them directly and does not depend on persistence. If anything new shows up, add it to plan.md → Implementation Conflicts before continuing. {plan: Implementation Conflicts}

- [X] T002 [TEST] Create `__tests__/helpers/memoryAsyncStorage.ts`. It exports a `Map`-backed AsyncStorage double:
  - `getItem`, `setItem`, `removeItem`, `clear` and `multiRemove` return Promises;
  - `__store` is the backing `Map`, for assertions;
  - `__reset()` clears it.

  It must be usable from a hoisted `vi.mock('@react-native-async-storage/async-storage', …)` and persist across `vi.resetModules()`: hold the `Map` on `globalThis.__MEMORY_ASYNC_STORAGE__`. {research R9}

- [X] T003 [TEST] **Feasibility spike (gate)** in `__tests__/integration/gameStatePersistence.test.ts` (first `describe`, kept as a smoke test):
  - mock AsyncStorage with T002's helper;
  - mock only what the store needs to import: `services/gameStatsApi`, `services/imageCache`, `services/audioCache`, `utils/deviceId`, `utils/collectionLoader`, and `services/location` if pulled in, plus whatever else the import fails on;
  - `await import('@/store/useGameStore')` and wait for hydration with `useGameStore.persist.hasHydrated()` / `onFinishHydration`;
  - `set` a value and assert that `game-store` was written;
  - then `delete globalThis.__GAME_STORE__`, `vi.resetModules()`, import again, and assert that the value is restored.

  **Gate**: if the real store cannot be loaded, record it under "Implementation notes", and switch T008, T009, T014(d/e) and T018 to a minimal Zustand `persist` store built from the exported helpers plus the same `onRehydrateStorage` fill-in call. Do not mark any test type N/A. {research R9}

---

## Phase 2: Foundational (blocking prerequisites)

- [X] T004 [P] [TEST] Unit tests in `__tests__/unit/utils/gameStatePersistence.test.ts` (written before T005; they fail until it exists):
  - **`selectPersistedMissionContent`**:
    - 50 missions + `currentChallenge='A'` → only key `A` (TC-1);
    - `currentChallenge=null` → `{}` (TC-2);
    - current mission missing or empty in memory → `{}`;
    - switching `A`→`B` follows `B`;
    - the result never has `cachedChallenges`.
  - **`fillFromSyncCopy`**:
    - empty memory + copy → full copy, `changed=true`;
    - memory `{A: snapshot}` + copy `{A: newer, B, C}` → `A` is the same reference as the snapshot, `B` and `C` added (FR-004/005, TC-5);
    - non-empty `cachedChallenges` kept;
    - nothing missing → `changed=false` and the original references;
    - `copy=null` → `changed=false`;
    - running it twice equals running it once.
  - **`createSizeLoggingStorage`**:
    - `enabled:false` → returns the same object;
    - `enabled:true` → `setItem` logs `Saved game-store: X KB` and delegates;
    - `getItem` and `removeItem` delegate unchanged.

  {contracts; data-model §4}

- [X] T005 [UI] Create `utils/gameStatePersistence.ts` exactly per [contracts/game-state-persistence.md](./contracts/game-state-persistence.md):
  - `selectPersistedMissionContent`;
  - `fillFromSyncCopy`;
  - `createSizeLoggingStorage(storage, { enabled = __DEV__, log })`. Use the type `StateStorage` from `zustand/middleware`, and KB to one decimal.

  Import `Task` / `Challenge` types from `services/dataSync`. Use typed signatures with no `any`. Add one short "why" comment on each rule: why other missions are not saved, and why the fill-in never overwrites. {FR-001, FR-002, FR-005, FR-011}

- [X] T006 [UI] In `types/gameTypes.ts` add to `GameState`:
  - `_syncCopyMissing: boolean`;
  - `restoreFromSyncCopy: () => Promise<void>`.

  In `store/useGameStore.ts` initial state (near `:166`) add `_syncCopyMissing: false`. Do **not** add it to `partialize`. {data-model §2}

**Checkpoint**: helpers exist and are unit-tested; the store compiles with the new fields.

---

## Phase 3: User Story 1: One mission saved, others restored (P1, MVP) 🎯

**Goal**:
- The saved `game-store` holds only the current mission.
- After every hydration, other missions and the list come from the sync copy, and the snapshot is never replaced.

**Independent test**:
- The integration test (T009) shows one mission in storage, and the restart restores the snapshot plus all copy missions.
- On a device, quickstart steps 2–7 pass.

### Tests for User Story 1

- [X] T007 [P] [US1] [TEST] Unit test `__tests__/unit/utils/gameStatePersistence.test.ts`: add a case where an old-format blob state (all missions + `cachedChallenges` in memory) passed through `selectPersistedMissionContent` yields one mission (FR-010 shrink on next save). {TC-9}

- [X] T008 [P] [US1] [TEST] `__tests__/integration/gameStatePersistence.test.ts` (after the T003 smoke block). Use a fixture of 3 missions (`A` geo with a `location`, `B`, `C`), written to the sync-copy keys `cached_challenges`, `cached_tasks` and `last_sync_time` in memory storage. Cases:
  1. **TC-1 / TC-2 / NFR-001**:
     - set `cachedTasks` for A/B/C + `currentChallenge='A'` → parsed `game-store.state.cachedTasks` has only `A`, and `cachedChallenges` is undefined;
     - `resetGame()` → `{}`.
  2. **TC-3 / FR-003**:
     - in storage, a game ACTIVE on geo mission A with `alertCircleCenter` set;
     - restart (module reset + import) → `cachedTasks.A` restored, and after timers flush `_taskDistancesToCenter` is non-empty;
     - the mocked `startLocationTracking` / location service was called.
  3. **TC-4**: same as 2 with the network mocks rejecting (no fetch is made anyway). Assert that no `syncData` call happened.
  4. **TC-5 / FR-004**: the sync copy's `A` has a changed task title → after restart `cachedTasks.A` still has the original title.
  5. **TC-6 / FR-005**: after restart, `cachedTasks` has `B`/`C` and `cachedChallenges` has 3 entries. `_syncCopyMissing === false`.
  6. **TC-7 / FR-008**: no game in storage, restart → `cachedChallenges.length === 3` after the fill-in, without calling `performSync`.
  7. **TC-9 / FR-010**: storage holds an old-format blob (all missions + list) with a game ACTIVE → loads without error, game fields intact; the next `set()` writes a one-mission blob.
  8. **Fill-in does not save needlessly**: when nothing is missing, `restoreFromSyncCopy` causes no `setItem('game-store')`.

  {FR-001–FR-006, FR-008, FR-010}

- [X] T009 [P] [US1] [TEST] Journey test `__tests__/e2e/missionRestartJourney.test.ts`. It uses the real store (or the T003 fallback) and the real `services/dataSync.loadCachedData`, with the same mocks as T008. Steps:
  1. The sync copy holds A/B/C. Select A and start the game: `setCurrentChallenge('A')`, then the start action used by `utils/commitMissionStart.ts`.
  2. Complete one task.
  3. "Kill": module reset.
  4. "Reopen": import and flush timers. The game is ACTIVE and the task status is kept.
  5. End the game (the store's end action).
  6. `setCurrentChallenge('B')`: `challengeData.code === 'B'`, and `cachedTasks.B` has tasks.
  7. Assert that `performSync` / `syncData` was never called.

  Header comment: this is the E2E level for this feature because the project has no device E2E runner (research R9). Device checks are in quickstart.md. {TC-3, TC-6, FR-007}

### Implementation for User Story 1

- [X] T010 [US1] [UI] `store/useGameStore.ts` `partialize` (`:2173-2222`): remove the `cachedChallenges` and `cachedTasks` lines (`:2213-2214`) and add `...selectPersistedMissionContent(state)`. Update the comment above `partialize` to say that other missions and the list are restored from the sync copy (see `restoreFromSyncCopy`). {FR-001, FR-002}

- [X] T011 [US1] [UI] `store/useGameStore.ts`: add the action `restoreFromSyncCopy` next to `loadCachedData` (`:1732`), per contract:
  - `loadCachedDataFromService()` in try/catch;
  - `null` → `set({ _syncCopyMissing: true })` + `log.warn`;
  - else `fillFromSyncCopy(get(), copy)`. If `changed`, `set({ cachedChallenges, cachedTasks })`. Clear `_syncCopyMissing` only if it was true;
  - `log.info` with the number of missions added.

  Never touch `challengeData`, `currentChallenge` or `lastSyncTime`. {FR-005, research R5}

- [X] T012 [US1] [UI] `store/useGameStore.ts` `onRehydrateStorage` (`:2223`): after the `if (!state) return;` guard, schedule `setTimeout(() => { useGameStore.getState().restoreFromSyncCopy(); }, 0)`. This runs for every game status. Keep the existing geo-distance block unchanged: it still reads `state.cachedTasks?.[currentChallenge]`, which the new `partialize` keeps. Add a comment explaining why this runs on every start (FR-008: the list is no longer in the blob). {FR-003, FR-005, FR-008}

- [X] T013 [US1] [UI] Verify there is no regression in the mid-game readers listed in research R2 (`app/index.tsx:80`, `GlobalMapView.tsx:46`, `app/task/[id].tsx`, `hint`, `reward`, `usePhotoValidationAutoResume.ts:60`, `triggerContentPrefetch :1628`, `end-intro` / `before-team-name` fallbacks). Read each one and confirm it uses only the current mission or `challengeData`. Note the result under "Implementation notes". No code change is expected. {FR-003}

**Checkpoint**: US1 is shippable on its own (with the rare missing-copy case behaving like today's offline first start).

---

## Phase 4: User Story 2: Missing sync copy (P2)

**Goal**: if the copy is unreadable after a resumed game, the mission list runs one normal sync instead of showing an empty list. No other sync is added.

**Independent test**: T014 passes, and quickstart step 8 passes.

- [X] T014 [P] [US2] [TEST] `__tests__/unit/app/challengesMissingCopy.test.tsx`. Render `app/challenges/index.tsx` with a mocked `useGameStore` selector state, following the existing screen tests' mocking style:
  - (a) `cachedChallenges=[]`, `_syncCopyMissing=true`, `isSyncing=false` → `performSync` is called once, and the empty-state text "Nėra prieinamų iššūkių." is not rendered while the sync is in progress (`isSyncing=true` rerender shows the loading state);
  - (b) after `performSync` fails (`isSyncing` back to false, `syncError` set) → `performSync` is **not** called again (no loop), and the error state is shown;
  - (c) `_syncCopyMissing=false` with a non-empty list → `performSync` is not called (FR-007).

  Add to `__tests__/integration/gameStatePersistence.test.ts`:
  - (d) storage without the sync-copy keys and a game ACTIVE → after restart `_syncCopyMissing === true` and the game fields are intact;
  - (e) a successful `performSync` (with mocked `syncData`) resets it to false.

  {FR-007, FR-009}

- [X] T015 [US2] [UI] `store/useGameStore.ts` `performSync` (`:1669`): include `_syncCopyMissing: false` in the success `set({...})` (`:1692`). {FR-009}

- [X] T016 [US2] [UI] `app/challenges/index.tsx`:
  - add a selector for `_syncCopyMissing` and `performSync` (individual selectors, like the existing ones at `:44-49`);
  - add `const missingCopySyncRef = useRef(false)` and an effect: `if (cachedChallenges.length === 0 && syncCopyMissing && !isSyncing && !missingCopySyncRef.current) { missingCopySyncRef.current = true; performSync(); }`;
  - add a one-line comment explaining why: a resumed game had no sync copy, and the ref gives one attempt per mount so offline it cannot loop.

  Leave the render order unchanged. {FR-009, 002-IMPL-03}

**Checkpoint**: the missing-copy edge case is handled; FR-007 still holds.

---

## Phase 5: User Story 3: Dev size log (P3)

**Goal**: development builds log the saved size on every save; production builds have no wrapper.

**Independent test**: T004's storage cases pass, and quickstart steps 1–2 show the log.

- [X] T017 [US3] [UI] `store/useGameStore.ts` (`:2170`): `storage: createJSONStorage(() => createSizeLoggingStorage(AsyncStorage, { log: (m) => log.debug(m) }))`. `enabled` defaults to `__DEV__`. {FR-011, TC-10}

- [X] T018 [P] [US3] [TEST] In `__tests__/integration/gameStatePersistence.test.ts`, with `__DEV__ = true` (the test setup default), assert that a `set()` produces a `Saved game-store:` debug log through a spy on the logger. Assert that the `enabled:false` path returns the raw storage (already in T004; reference it, do not duplicate it). {TC-10}

**Checkpoint**: all user stories are complete.

---

## Phase 6: Polish and cross-cutting

- [X] T019 [P] [UI] `docs/CHANGELOG.md`: add an entry under the next version. It should cover:
  - the saved game state holds only the current mission (~360 KB → one mission's size per save);
  - other missions are restored from the sync copy on start;
  - a dev-only size log;
  - a missing copy triggers one sync from the mission list.

  Keep the house style of `docs/CHANGELOG.md`. {DoD}

- [X] T020 [P] [UI] `docs/ideas/ARCHIVE_PHOTO_FREEZE.md` section "Šalutinis radinys: `cachedTasks` žaidimo būsenoje" (`:59`): add a line that this is addressed by `city-mission-hub/specs/002-persist-current-mission-only` and state the result. Do not rewrite the analysis. {DoD}

- [X] T021 [P] [UI] `docs/DOCUMENTATION.md`: in the section that describes the game store or persistence (find it by grep for `persist` or `game-store`; if none exists, add a short paragraph under the store section), state:
  - what is saved;
  - that other missions come from the sync copy after hydration;
  - the `_syncCopyMissing` flag.

  {DoD}

- [X] T022 [UI] **Companion change, separate commit, same release** (research R10): `constants/gameDefaults.ts`:
  - `LOCATION_CHECK_DEFAULTS.locationUpdateThrottle: 900`;
  - `WEBVIEW_DEFAULTS.locationUpdateInterval: 900`.

  Update their trailing comments ("~1 s; 900 so a fix arriving ~1000 ms ± jitter is not dropped"). Grep `__tests__` on this branch for hard-coded `2000` tied to these constants and update only those. Add a CHANGELOG line. Tell the user it is a separate commit. {R10}

- [X] T023 [UI] Static checks on the changed files: `npx tsc --noEmit` (compare against the `prod` baseline; only new errors matter) and `npm run lint`. Fix new warnings in the new and edited files. Do **not** run the test suites unless the user asks (project convention). {constitution 4}

- [X] T024 [TEST] Hand-off: list the test commands for the user:
  - `npx vitest run __tests__/unit/utils/gameStatePersistence.test.ts __tests__/unit/app/challengesMissingCopy.test.tsx __tests__/integration/gameStatePersistence.test.ts __tests__/e2e/missionRestartJourney.test.ts`;
  - then `npm run test:ci`.

  Point to the quickstart device checks (TC-3, TC-4, TC-6 on Android are required by the DoD). {DoD}

---

## Dependencies

```
T001 ─┐
T002 ─┴─▶ T003 (gate) ──────────────┐
T004 ─▶ T005 ─▶ T006 ───────────────┼─▶ US1: T007, T008, T009 (tests, [P]) ─▶ T010 ─▶ T011 ─▶ T012 ─▶ T013
                                    │
                                    └─▶ US2: T014 [P] ─▶ T015 ─▶ T016        (needs T011 for the flag)
                                        US3: T017 ─▶ T018                    (needs T005)
Polish: T019–T021 [P] after the stories; T022 independent (separate commit); T023 ─▶ T024 last
```

- US1 depends on Foundational (T004–T006) and on the T003 gate decision for its integration and journey tests.
- US2 depends on US1's `restoreFromSyncCopy` (T011), which sets the flag.
- US3 depends only on T005. It edits the same file as US1 (`store/useGameStore.ts`), so do it after T012 to avoid conflicting edits.
- `store/useGameStore.ts` is touched by T006, T010, T011, T012, T015 and T017. These run sequentially.

## Parallel Execution Examples

- **Foundational**: T004 (unit tests) can be written while T002/T003 run.
- **US1 tests**: T007, T008 and T009 are different files. Write them together.
- **US2**: T014 (screen test) can be written in parallel with US1 implementation.
- **Polish**: T019, T020 and T021 touch different docs. T022 can be done at any time, since it touches a different file and is a separate commit.

## Implementation Strategy

1. **MVP = US1** (T001–T013). It removes the growing save cost and keeps mid-game restart working. It can ship alone if needed.
2. **US2** adds the missing-copy safety net (rare case).
3. **US3** adds the dev size log, which is used for the before/after numbers in the PR.
4. Ship together with **T022** (900 ms) in one release, as separate commits.

## Implementation notes (deviations from the task text)

- **Branch**: `002-persist-current-mission-only`, created from `prod` (`7134a26`) on 2026-10-20 at the owner's request. Nothing is committed (the owner commits).
- **T003 spike**: written as the first `describe` ("real store under test") in `__tests__/integration/gameStatePersistence.test.ts`, but **not executed** (project rule: tests are run by the owner). No existing test loads the real `useGameStore`, so this block is the gate. If it fails, apply the fallback described in T003. The shared loader is `__tests__/helpers/gameStoreHarness.ts` (`openApp`, `killApp`, `runStartupWork`, fixtures).
- **Mocks in the store tests**:
  - the logger is mocked, which keeps the output pristine and lets the tests assert the warn/debug lines;
  - `services/dataSync` keeps the real `loadCachedData` and mocks only `syncData`;
  - network services, image/audio prefetch and device ID are mocked.
- **`services/location` is loaded with `require()`** inside store actions, where `vi.mock` cannot intercept it. The tests therefore replace `startLocationTracking` with a spy via `setState` after hydration, before the deferred startup work runs. The journey test uses a virtual mission, so no location code runs.
- **T013 (readers)**: re-checked against research R2. All mid-game readers use `cachedTasks[currentChallenge]` or `challengeData`, so no code change was needed.
- **T014 deviation**: the decision "sync because the copy is missing" was extracted into `shouldSyncForMissingCopy()` in `utils/gameStatePersistence.ts`. It is unit-tested there, including the no-loop and FR-007 cases, instead of rendering the whole `app/challenges/index.tsx`. That screen pulls auth, subscription, tab view and race components, which no existing test mocks. The screen only wires the function to a `useRef` one-shot effect. Cases (d) and (e) are in the integration test as planned.
- **T018**: the size-log assertion is in the integration test's "dev size log (US3)" block.
- **T022 (900 ms)** is applied in `constants/gameDefaults.ts` with its own CHANGELOG entry. Commit it **separately** from the 002 files. No test hard-codes 2000 for these constants.
- **T023**: `tsc --noEmit` gives 105 errors both before (`prod`) and after, with an identical set apart from paths. Lint shows 0 errors; the warnings are all pre-existing lines.

## Task Completeness Checklist

- [x] Every FR (001–011) maps to at least one implementation task and one test task: FR-001/002 → T005, T010 / T004, T008; FR-003 → T012, T013 / T008, T009; FR-004/005 → T005, T011 / T004, T008; FR-006 → T011 / T009; FR-007 → T016 / T009, T014; FR-008 → T012 / T008; FR-009 → T011, T015, T016 / T014; FR-010 → T010 / T007, T008; FR-011 → T005, T017 / T004, T018.
- [x] Every TC (1–10) is covered by an automated test; TC-3/4/6 are also covered by device checks (quickstart).
- [x] Unit, integration and E2E-level tests are all present (no test type marked N/A).
- [x] The contract module has unit tests (T004).
- [x] All tasks follow the checklist format with ID, stream, story label where required, and file path.
