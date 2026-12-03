# Implementation Plan: Persist Only the Current Mission in Game State

**Branch**: `002-persist-current-mission-only` | **Date**: 2026-10-20 | **Spec**: [spec.md](./spec.md)
**Input**: Feature specification `specs/002-persist-current-mission-only/spec.md`
**Code base**: `city-alert` branch `prod` (`7134a26`). Implement on a branch created from `prod`, not from `001_smooth_navigation` (spec 003, held back for more testing). Branching is done by the user.

## Summary

The mobile game store saves its state to AsyncStorage after every `set()`, and that state includes every active mission's tasks plus the full mission list (~360 KB). This plan makes the saved state carry **only the current mission's tasks**:
- `partialize` keeps `cachedTasks[currentChallenge]` and drops `cachedChallenges`.
- After every hydration, a new store action `restoreFromSyncCopy()` fills in the missing missions and the mission list from the sync copy that `services/dataSync` already keeps on the phone. It **never** replaces tasks already in memory, so the game-start snapshot survives a mid-game restart.
- If the copy is unreadable after a resumed game, the mission list screen triggers the normal sync once.
- A dev-only storage wrapper logs the saved size.

The pure logic lives in a new `utils/gameStatePersistence.ts`, so it can be tested without the store. No new dependencies. No backend, API or schema changes.

Decisions: [research.md](./research.md). State shapes and merge rule: [data-model.md](./data-model.md). Module contract: [contracts/game-state-persistence.md](./contracts/game-state-persistence.md). Device checks: [quickstart.md](./quickstart.md).

## Implementation Conflicts

**Status**: No Conflicts Found

- `specs/001-fixed-task-ring/plan.md`: `city-alert-web` only.
- `specs/main/plan.md`: Storybook stories. The Storybook fixtures set `cachedTasks` / `cachedChallenges` directly in the store (`.storybook/fixtures/stores.ts`, `archivePhotos.ts`, `MissionTaskPreview.tsx`). They do not go through persistence, so they are unaffected.
- `specs/003-smooth-user-location/plan.md`: adds optional fields to the persisted location objects and edits `updateLocationFromGPS` / `requestLocation`. It does not touch `partialize`, `onRehydrateStorage`, `performSync` or the mission list. If 003 is merged later, `store/useGameStore.ts` merges with no overlapping hunks.

**Existing behaviour this feature intentionally changes (inside its own scope)**:
- `partialize` no longer saves `cachedChallenges` or other missions' tasks (`store/useGameStore.ts:2213-2214`).
- `onRehydrateStorage` (`:2223`) additionally schedules `restoreFromSyncCopy()`.
- `performSync` (`:1669`) additionally clears `_syncCopyMissing` on success.
- `app/challenges/index.tsx` gets a one-shot sync effect for the missing-copy case.

**Conflict Check Date**: 2026-10-20
**Checked Against**: `specs/001-fixed-task-ring/plan.md`, `specs/main/plan.md`, `specs/003-smooth-user-location/plan.md`

---

## Technical Context

**Language/Version**: TypeScript ~5.9 (strict)
**Primary Dependencies**: Expo 54 / React Native 0.81.5, Zustand ^4.5.7 (`persist`, `createJSONStorage`), `@react-native-async-storage/async-storage` ^2.2.0. **No new dependencies.**
**Storage**: AsyncStorage key `game-store` (shape change: fewer fields). The sync-copy keys `cached_challenges`, `cached_tasks` and `last_sync_time` are read only.
**Testing**:
- Vitest 1.x (jsdom) for unit and integration tests.
- The integration and "journey" tests load the real store over an in-memory AsyncStorage mock (feasibility spike first).
- Manual Android checks per quickstart.
**Target Platform**: Android (primary), iOS (sanity)
**Project Type**: mobile (`city-alert` only)
**Performance Goals**:
- Saved blob independent of the catalogue size, ≤ ~60 KB with today's content (NFR-001).
- Mid-game resume no slower than today (NFR-002).
**Constraints**:
- Offline mid-game restart must work (FC-1).
- Game-start snapshot preserved (FR-004).
- No extra sync after a game (FR-007).
**Scale/Scope**:
- 1 new util (~80 lines) and edits in `store/useGameStore.ts` (~30 lines), `app/challenges/index.tsx` (~10 lines) and `types/gameTypes.ts` (2 fields).
- 4 test files.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

**Applicable Constitution**: frontend
**Source Documents**:
- `../.ai_project_memory/constitution.md` (core principles)
- `../.ai_project_memory/constitution-frontend.md` (stack-specific)

### Compliance Checklist

- [x] **1.1 Single Responsibility**: the persistence rules go into a pure `utils/gameStatePersistence.ts`. The store only wires them in.
- [x] **1.1 Root directory discipline**: no root files. The new file goes in `utils/`, tests in `__tests__/`.
- [x] **1.2 Naming**: camelCase for the util and the action (`gameStatePersistence.ts`, `restoreFromSyncCopy`).
- [x] **1.3 No silent failures / structured logging**: a missing or failed copy read is logged with `log.warn` and sets an explicit flag. The size log uses the namespaced logger at DEBUG, dev only.
- [x] **1.4 Comments for why**: comments explain why other missions are not saved and why the fill-in never overwrites.
- [x] **2 Security**: no credentials. The stored content is mission data already on the device.
- [x] **3 Git**: the user performs all git operations. Conventional commit suggested: `perf: persist only the current mission in game state`.
- [x] **4 / Coding standards — Testing**: unit, integration and E2E-level coverage are planned (research R9). There is no device E2E runner, so the E2E level is a store-level restart journey test plus manual device checks. This is stated explicitly; no test type is marked N/A.
- [x] **Frontend V. State management**: stays in Zustand `persist` with AsyncStorage, the existing mechanism.
- [x] **Frontend IX. Anti-patterns**: no new `any` in new code (typed helpers). It reduces the weight of `useGameStore`'s persisted state.
- [x] **Coding standards — fix root cause, no duplicates**: one shared copy reader (`services/dataSync.loadCachedData`) is reused. Nothing is duplicated.

**Violations Found**: None.
**Remediation**: N/A.

**Post-design re-check (after Phase 1)**: still compliant. The design adds one internal flag and one action, and no new layer.

## Project Structure

### Documentation (this feature)
```
city-mission-hub/specs/002-persist-current-mission-only/
├── spec.md                              # Feature specification (input)
├── plan.md                              # This file
├── research.md                          # Phase 0
├── data-model.md                        # Phase 1
├── contracts/game-state-persistence.md  # Phase 1 (internal module contract; no HTTP API)
├── quickstart.md                        # Phase 1 (device checks)
├── checklists/requirements.md           # Spec quality checklist
└── tasks.md                             # Phase 2 (/n-107-tasks, not created here)
```

### Source Code (`city-alert/`)
```
utils/
└── gameStatePersistence.ts        # NEW: selectPersistedMissionContent, fillFromSyncCopy, createSizeLoggingStorage
store/
└── useGameStore.ts                # partialize, storage wrapper, restoreFromSyncCopy, onRehydrateStorage, performSync flag reset
types/
└── gameTypes.ts                   # _syncCopyMissing, restoreFromSyncCopy in GameState
app/challenges/
└── index.tsx                      # one-shot sync when the copy is missing
__tests__/
├── unit/utils/gameStatePersistence.test.ts           # NEW
├── unit/app/challengesMissingCopy.test.tsx           # NEW (screen effect)
├── integration/gameStatePersistence.test.ts          # NEW (real store, restart via module reset)
└── e2e/missionRestartJourney.test.ts                 # NEW (play → kill → reopen → finish → start another)
docs/
├── CHANGELOG.md                   # entry
└── ideas/ARCHIVE_PHOTO_FREEZE.md  # side-finding section → link to this spec (DoD)
```

**Structure Decision**: single mobile project `city-alert`, following the existing `utils/` + `store/` + `__tests__/{unit,integration,e2e}` layout.

## Phase 0: Outline & Research

Done: [research.md](./research.md). There were no NEEDS CLARIFICATION items in the Technical Context. Topics resolved:
- R1 save mechanics;
- R2 readers;
- R3 startup flow;
- R4 partialize;
- R5 fill-in;
- R6 missing copy;
- R7 size log;
- R8 upgrade;
- R9 testing;
- R10 companion throttle change.

## Phase 1: Design & Contracts

Done: [data-model.md](./data-model.md), [contracts/game-state-persistence.md](./contracts/game-state-persistence.md), [quickstart.md](./quickstart.md).
Stack constitution: **no update**. No new technology and no new commands.

## Phase 2: Task Planning Approach

*This section describes what `/n-107-tasks` will do. It is not executed during /plan.*

**Order**
1. **Spike**: confirm the real `useGameStore` loads in Vitest with an in-memory AsyncStorage mock, and that a second import after `delete globalThis.__GAME_STORE__` + `vi.resetModules()` hydrates from the same storage. Gate: if it fails, switch the integration and journey tests to a minimal Zustand store built from the exported helpers (research R9).
2. **Tests first** (written, not run, per the project workflow):
   - unit tests for the three helpers;
   - integration tests for TC-1–TC-5, TC-9 and FR-009;
   - journey test for TC-3/4/6;
   - screen effect test for TC-7 / FR-009.
3. **Util**: `utils/gameStatePersistence.ts`.
4. **Store**:
   - types;
   - `partialize`;
   - storage wrapper;
   - `restoreFromSyncCopy` + call in `onRehydrateStorage`;
   - `_syncCopyMissing` reset in `performSync`.
5. **Screen**: `app/challenges/index.tsx` effect.
6. **Docs**: CHANGELOG, `ARCHIVE_PHOTO_FREEZE.md` side-finding link.
7. **Companion (separate commit, same release)**: `constants/gameDefaults.ts`, set `locationUpdateThrottle` and `locationUpdateInterval` to 900 (research R10).
8. **Verification**: `tsc`, lint, test run when the user asks, quickstart checks on device.

**Estimated Output**: ~15 tasks. Most are sequential, because they share `store/useGameStore.ts`. The test files are parallel [P].

## Dependencies Analysis

### Prerequisites

| Dependency | Source | Status | Notes |
|------------|--------|--------|-------|
| Sync copy written on every successful sync | `services/dataSync.saveCachedData` | Required, exists | Read only |
| Sync skipped mid-game | `app/index.tsx:258` | Exists, unchanged | The reason the fill-in is needed |

### Provides (to other features)

| Output | Used By | Description |
|--------|---------|-------------|
| Small saved blob | Companion 900 ms throttle change; spec 003 (later) | Makes more frequent `set()` calls affordable |
| `utils/gameStatePersistence.ts` | Future persistence changes | Single place for what is saved and how it is restored |

---

## Work Streams

### Active Streams for This Feature

- [ ] [API] - Backend endpoints and services
- [x] [UI] - Store, util and one screen effect in `city-alert`
- [ ] [DB] - Database changes
- [x] [TEST] - Unit, integration and journey tests, plus a test-infra spike for loading the real store
- [ ] [INFRA] - Infrastructure changes
- [ ] [INT] - Integration coordination

### Stream Dependencies

- [TEST] journey and integration tests depend on the spike result. The unit tests do not depend on anything.
- [UI] store changes depend on the util.

---

## Complexity Tracking

No constitution violations. Nothing to justify.

---

## Use Case Specific NFRs

### Performance

| Requirement | Target | Measurement |
|-------------|--------|-------------|
| Saved state size (NFR-001) | Independent of mission count; ≤ ~60 KB with today's content | Integration test asserts that the stored `game-store` contains one mission; dev size log on device (quickstart 1–2) |
| Mid-game resume (NFR-002) | No slower than today | Same single hydration plus one copy read that replaces the data previously parsed from the blob; device check (quickstart 3) |

### Scalability

| Requirement | Target | Measurement |
|-------------|--------|-------------|
| Catalogue growth | Save cost constant as missions are added | Unit test: 50 missions in memory → persisted `cachedTasks` has 1 key |

---

## Acceptance Criteria

### BRD Traceability

*There is no BRD for this feature. Functional and non-functional IDs refer to `spec.md` (FR-001–FR-011, NFR-001–NFR-002, TC-1–TC-10). Implementation details derived from them use `[002-IMPL-xx]`.*

### Saved state
- [FR-001] The saved `game-store` holds only `cachedTasks[currentChallenge]`, or `{}` when no mission is selected (TC-1, TC-2).
- [FR-002] The saved `game-store` has no `cachedChallenges`. `challengeData` is still saved.
- [FR-010] An old-format blob loads without error and is shrunk on the next save (TC-9).
- [NFR-001] The saved size does not grow with the number of missions.
- [002-IMPL-01] The persistence rules live in pure helpers in `utils/gameStatePersistence.ts` with unit tests (derived from FR-001/FR-002).

### Restart and restore
- [FR-003] A mid-game restart restores the current mission's tasks from the saved state. Markers, distances, dead zones and GPS restart work online and offline (TC-3, TC-4).
- [FR-004] The current mission's tasks after a restart are the game-start snapshot, even when the sync copy has newer content (TC-5).
- [FR-005] After hydration, missing missions and the mission list are filled in from the sync copy. Tasks already in memory are never replaced.
- [FR-006] After a resumed game ends, any mission can be listed and started offline (TC-6, TC-8).
- [002-IMPL-02] The fill-in runs after every hydration and calls `set()` only when something was missing (derived from FR-005/FR-008).

### Sync behaviour
- [FR-007] Ending a game triggers no sync when the copy exists.
- [FR-008] The "no available missions" state is not shown while a sync copy exists (TC-7).
- [FR-009] If the copy is unreadable after a resumed game, the mission list runs the normal sync once and shows the loading state meanwhile.
- [002-IMPL-03] The missing-copy sync is limited to one attempt per screen mount (no offline retry loop; derived from FR-009).

### Diagnostics
- [FR-011] Development builds log the saved size on every save. Production builds have no wrapper and no extra log (TC-10).

### Done
- Unit, integration and journey tests written. They are run by the user or on request.
- Quickstart device checks pass on Android.
- `ARCHIVE_PHOTO_FREEZE.md` side-finding points to this spec.
- CHANGELOG entry.

---
*Based on Constitution - See `../.ai_project_memory/constitution.md`*
