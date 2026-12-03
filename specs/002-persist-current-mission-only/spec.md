# Persist Only the Current Mission in Game State Specification

**Feature Branch**: `002-persist-current-mission-only`
**Created**: 2026-10-12
**Status**: Done — only the current mission's tasks are persisted (`selectPersistedMissionContent`, `store/useGameStore.ts`); released in prod2. (status updated 2026-12-03)
**Priority**: Medium
**Input**: User description: "Persist only the current mission's tasks in game-store (city-alert mobile). Today partialize persists cachedTasks for ALL active missions (~330 KB, grows with every new mission) plus cachedChallenges; zustand persist JSON.stringifies this on every set() on the JS thread (GPS every ~2s). Change: persist only cachedTasks[currentChallenge]; on mid-game cold start (sync is skipped) the active mission's tasks must still come from persisted state, and the other missions must be backfilled from the sync copy so that after the game ends in the same session other missions remain startable. Gameplay snapshot semantics (tasks frozen at game start) must stay." — "ateity misijų tik daugės, todėl tikrai reikia saugoti vienos misijos"

---

## 1. Primary User Story

As a **player in the middle of a mission**, I want the app to stay responsive while I walk and play, no matter how many missions the app offers, so that the screen does not stutter or lag because the app keeps re-saving content of missions I am not playing.

## 2. Details

**Problem:** The mobile app saves the player's game state to the phone after **every** state change: a GPS update every ~2 s while walking, the shrinking circle, task progress. That saved state currently contains the tasks of **all** active missions (~330 KB for 20 missions) and the full mission list (~27 KB), although only the current mission is needed during a game. The whole state is rebuilt and written on the app's single logic thread each time, so the cost grows with every mission added to the catalogue. The same mission content is already stored separately on the phone by the data sync, so the copy in the game state is redundant for every mission except the one being played.

Measured (2026-10-12, bundled data): all-missions tasks ~330 KB; one mission 4–28 KB (median 16 KB). Serialising the full state takes ~0.6 ms on a laptop; ~6–20 ms is expected on a mid-range Android phone (not measured on a device). Background analysis: `city-alert/docs/ideas/ARCHIVE_PHOTO_FREEZE.md` → "Šalutinis radinys".

The redundant copy has one real job today: when the app is restarted in the middle of a game, the data sync is skipped (`city-alert/app/index.tsx:258`). The game is restored only from the saved game state: map markers, distances, dead zones and GPS restart (`city-alert/store/useGameStore.ts:2276`). That job must keep working for the current mission.

**Requirement Conflicts:** Requirement conflict check completed — no conflicts found (checked against `specs/001-fixed-task-ring`, web-only, and `specs/main` on 2026-10-12).

## 3. Workflow

**Business Workflow:**
- Step 1: Player opens the app with no game in progress → the app shows the mission list (from the phone's sync copy at once, refreshed by the usual startup sync).
- Step 2: Player starts a mission → from then on the saved game state contains only that mission's tasks and description, plus progress.
- Step 3: During the game the app keeps saving progress as today, but each save is limited to one mission's content.
- Step 4: Player closes or the OS kills the app mid-game, then reopens it → the game resumes from the saved state with the current mission's tasks exactly as they were when the game started. Other missions are loaded from the phone's sync copy.
- Step 5: The game ends in that same session → the player returns to the mission list and can start any other mission. No extra sync is triggered by the game ending.

**Test Cases / Acceptance Scenarios:**
- **TC-1:** Saved state holds one mission — Given 20 active missions and a game in progress for mission A, when the game state is saved, then the saved state contains tasks for mission A only and no full mission list.
- **TC-2:** Saved state with no game — Given no mission is selected, when the game state is saved, then it contains no mission tasks and no mission list.
- **TC-3:** Mid-game restart, online — Given a game in progress for mission A, when the app is killed and reopened, then the map shows mission A's task markers and status, distances and dead zones are recalculated, and GPS tracking resumes, all as today.
- **TC-4:** Mid-game restart, offline — Given TC-3 with no internet connection, then the result is the same as TC-3.
- **TC-5:** Snapshot kept — Given mission A was changed on the server after the game started, when the app is restarted mid-game, then the game still uses mission A's tasks as they were at game start.
- **TC-6:** Other missions after a resumed game — Given the app was restarted mid-game (sync skipped), when that game ends and the player opens the mission list, then all missions from the last sync copy are listed and any of them can be started, including offline.
- **TC-7:** Mission list never flashes empty — Given a sync copy exists on the phone, when the app starts (with or without a game in progress), then the "no available missions" message is never shown, not even briefly.
- **TC-8:** Screens that name missions — Given a resumed game session (TC-6), when the player opens game history, race history, race code or race creation screens, then mission titles and data resolve as today.
- **TC-9:** Upgrade mid-game — Given a player on the previous app version with a game in progress, when they update and reopen the app, then the game resumes as in TC-3, and the next save shrinks the saved state to one mission.
- **TC-10:** Dev size log — Given a development build, when the game state is saved, then the log shows the size of the saved state. In a production build nothing extra is logged.

**Edge Cases:**
- **Sync copy missing or unreadable** after a mid-game restart (e.g. the copy was never written or is corrupt): the current game is unaffected because it uses its own saved mission. When the game ends, the app MUST run the normal sync before showing the mission list, instead of showing an empty list. *(Informed default — the copy is written on every successful sync, so this should be rare.)*
- **Saved state from an older version** contains all missions: it is accepted as is on the first load and replaced by the one-mission form on the next save (TC-9).
- **Player switches mission without playing** (opens mission A, goes back, opens mission B): the saved state follows the currently selected mission.
- **Game ends or is reset** (current mission cleared): the saved state stops holding mission tasks; the missions in memory stay available for the rest of the session.
- **Paused geo game** restarted: behaves like an active game (sync skipped today for both), so TC-3/TC-4 apply.

---

## 4. Requirements

**Requirement Documents:**
- No BRD/Jira/Confluence/Figma. Requirements come from the stakeholder dialogue (Clarifications) and code inspection on 2026-10-12.

**Functional Requirements:**
- **FR-001**: The saved game state MUST contain tasks of the currently selected mission only, and none when no mission is selected. {Source: User, ID: N/A}
- **FR-002**: The saved game state MUST NOT contain the full mission list. The current mission's description stays saved as today. {Source: Clarification R1-Q1, ID: N/A}
- **FR-003**: On a restart with a game in progress or paused, the current mission's tasks MUST be restored from the saved game state, so that restoring the game (markers, distances, dead zones, GPS restart) works exactly as today, online and offline. {Source: User, ID: N/A}
- **FR-004**: The current mission's tasks used by a game MUST remain the ones the game started with (snapshot), even if newer content exists on the phone or server. {Source: User, ID: N/A}
- **FR-005**: On a restart where the data sync is skipped, the app MUST fill in all other missions and the mission list from the phone's last sync copy, without replacing the current mission's restored tasks. {Source: User, ID: N/A}
- **FR-006**: After a resumed game ends in the same session, the player MUST be able to see and start any mission from the last sync copy without an internet connection. {Source: User, ID: N/A}
- **FR-007**: The end of a game MUST NOT trigger an additional data sync. Sync timing stays as today (once per app launch when no game is in progress). Exception: the missing-copy edge case. {Source: Clarification R1-Q2, ID: N/A}
- **FR-008**: The mission list MUST NOT show the "no available missions" state while a sync copy exists on the phone. {Source: AI/Specify (consequence of FR-002), ID: N/A}
- **FR-009**: If no sync copy can be read after a mid-game restart, the app MUST run the normal sync when the game ends, before the mission list is shown. {Source: AI/Specify, ID: N/A}
- **FR-010**: A saved state from a previous app version MUST load without errors or data loss and be reduced to the one-mission form on the next save. {Source: AI/Specify, ID: N/A}
- **FR-011**: In development builds, each save MUST log the size of the saved state; production builds MUST NOT add this logging. {Source: Clarification R1-Q3, ID: N/A}

**Feature-Specific Non-Functional Requirements (NFRs):**
- **NFR-001**: The size of the saved game state MUST NOT grow with the number of missions in the catalogue. With today's content it MUST be at most one mission's tasks plus progress (≈ ≤ 60 KB vs ≈ 360 KB today).
- **NFR-002**: Mid-game resume MUST be no slower than today.

**Out of Scope:**
- **Reducing how often the state is saved (debounce)** — Clarification R1-Q4; revisit only if stutter remains after this change.
- **Sync after a game or time-based sync** (e.g. "re-sync if the last sync is older than N hours") — not existing behaviour today; can be a separate feature.
- **Changing the phone's sync copy or the mission file cache** — they are used as they are.
- **The screen freeze after an extra photo** — tracked separately in `ARCHIVE_PHOTO_FREEZE.md`; this feature is not expected to fix it.

**Clarifications:**
- 2026-10-12 Q: Should the mission list (~27 KB, grows with missions) also be removed from the saved state? → A: Yes, do not save it; restore it from the sync copy.
- 2026-10-12 Q: After a game resumed mid-session ends, how should other missions be obtained — from the copy only, or from the copy plus a new sync? → A: Copy only. Verified: there is no existing time-based or post-game sync trigger — `lastSyncTime` is stored but never read for decisions, `SYNC_TOTAL_BUDGET_MS` is a per-sync budget, and mission versions are checked only during sync.
- 2026-10-12 Q: How do we confirm the improvement? → A: Size criterion (state does not grow with missions) plus a dev-only log of the saved state size.
- 2026-10-12 Q: Is write debouncing (option C) out of scope? → A: Yes.

---

## 6. Definition of Done

- FR-001 to FR-011 implemented and verified
- TC-1 to TC-10 covered by unit, integration and e2e tests (per coding standards)
- Edge cases above handled and tested
- Manual check on an Android device: mid-game kill and reopen, online and offline (TC-3, TC-4, TC-6)
- `ARCHIVE_PHOTO_FREEZE.md` side-finding section updated to point to this spec

---

## 8. Key Entities

**Saved game state:** what the app writes to the phone to survive restarts.
- **Purpose:** resume a game exactly where it was.
- **Key attributes after change:** progress, current mission description, current mission tasks (snapshot). No other missions, no mission list.
- **Relationships:** restored on start; on a mid-game restart it is the only source of the current mission's tasks.

**Sync copy:** mission list and all missions' tasks stored on the phone by the last successful data sync.
- **Purpose:** offline mission list and fallback content.
- **Key attributes:** missions, tasks per mission, last sync time.
- **Relationships:** written by every successful sync; after this change it is the source for all non-current missions on a mid-game restart.

---

## 11. Feature-Specific Constraints

**FC-1:** Restart without sync
- **Description:** With a game in progress the app does not sync on start, so restoring cannot depend on the network.
- **Impact:** both the current mission (saved state) and the other missions (sync copy) must come from the phone.

### Feature-Specific Assumptions

**FA-1:** A sync copy exists whenever a game was started, because a game can only be started after the mission list was loaded by a sync or from the copy. Validation: FR-009 covers the rare case where it is unreadable.

**FA-2:** The device-side serialisation cost (~6–20 ms per save) is an estimate scaled from a laptop measurement. Validation: the dev size log (FR-011) and optional on-device profiling.

---

## 12. References

**Project Context:**
- Constitution: `.ai_project_memory/constitution.md`, `.ai_project_memory/constitution-frontend.md`
- Architecture: `.ai_project_memory/architecture.md`

**Related Specifications / Docs:**
- `city-alert/docs/ideas/ARCHIVE_PHOTO_FREEZE.md` — origin of this finding
- Upcoming: map user-location smoothing spec (separate feature)

**Code touchpoints (for planning, verified 2026-10-12):**
- `city-alert/store/useGameStore.ts:2173` (persist `partialize`), `:2213-2214` (`cachedChallenges`, `cachedTasks`), `:2276` (rehydration uses current mission tasks)
- `city-alert/app/index.tsx:258` (sync skipped while a game is active or paused)
- `city-alert/services/dataSync.ts` (`loadCachedData`, `cached_tasks` / `cached_challenges`)
- `city-alert/app/challenges/index.tsx:459` (empty mission-list state)
