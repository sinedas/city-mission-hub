# Workspace: Start Location, Pause and Started Task Specification

**Feature Branch**: `010-workspace-live-game-state`
**Created**: 2026-11-04
**Status**: Backend committed `8e9099b` 2026-11-04 on `prod` (deployed); app side in prod2; workspace committed (`12a7c92`). Device / workspace check not recorded. (status updated 2026-12-03)
**Priority**: Medium
**Input**: User description: "When a player starts a mission I want to see the start location on the map in city-alert-workspace. I also want to see that the game was paused, and that a task was started (e.g. the player has only just begun it). Changes in city-alert, backend and workspace. The workspace must never be run against the production backend from the author's current computer, so the workspace part is written without a run-time check and checked later on another computer."

---

## 1. Primary User Story

As a **content manager / support person** looking at a game in the workspace, I want to see where the player started the mission, whether the game is paused right now, and which task the player is on even before it is finished.

**Why the start location:** some players start a game and quit, and the reason is unknown. If the start point was near the edge of the task circle, or on the far side of it, or far from the first task, it often explains why (GPS drift, starting in the wrong place, the circle not matching where they stood). Pause only needs the current state: when a game is still "running" it should be clear whether the player paused it or left it.

## 2. Details

**What exists today (checked in code 2026-11-04):**

| Wanted | Today |
|---|---|
| Start location | Nothing. `POST /v1/game/start` carries user, challenge, time limit, tasks total, team name, app version, device info. The `games` table has no location column. |
| Pause | Only in the app store: `pauseGame` sets `gameStatus: 'PAUSED'` and `resumeGame` sets it back (`useGameStore.ts`). The backend is never told; `games.status` stays `in_progress`. Geo missions lose 3 minutes per pause (`GEO_PAUSE`). |
| Task started | `startTask` only sets `taskStatuses[id] = 'started'` and a start time in the store. `_logTaskEventToBackend` is called for `completed` and `failed` only, so `game_tasks` gets a row only when a task ends. A task in progress, or one that was started and abandoned, is invisible. `games.tasks_started` is updated only at those same moments. |

**Related finding (not in scope, noted):** the app sends `task.lat/lng` (the task's own coordinates) as the task event `location`, while `TaskEvent.location` in the workspace is documented as "where the player actually was". The route map therefore draws task points, not the player's positions. The start location is the first place the player's real position reaches the backend.

**Race games:** in race mode the game is created by the race join (`/v1/race/:raceCode/join`), not by `/v1/game/start`. The start location is therefore added to both existing calls.

**Decision:** no new endpoints for the start location and the started task: the existing calls get optional fields. Additive changes only, in the order backend → workspace → app. Every new field is optional, so older app versions (which do not send them), older games and a workspace deployed before the app all keep working; the new parts simply do not show. The backend ignores unknown or missing fields and never rejects a request because a new field is absent or malformed (a bad start location is dropped, the game is still created).

## 3. Changes

### 3.1 Backend (city-alert-backend)

- **Migration `28-game-live-state.sql`**, columns on `games`, all nullable or defaulted: `start_location JSONB` (`{lat, lng, accuracy}`), `paused_at TIMESTAMP` (NULL = not paused), `pause_count INTEGER DEFAULT 0`. The migration only adds columns, so the old backend code keeps working on the new schema.
- **`POST /v1/game/start`** and **race join** accept an optional `startLocation: { lat, lng, accuracy? }`. Coordinates validated (finite, in range); an invalid value is dropped and the game is created anyway.
- **Task `started`**: the existing `POST /v1/game/:gameId/task` accepts `event: 'started'` (the column comment already lists it). It inserts the row with status `started`. When `completed` / `failed` arrives for a task that already has a `started` row in the same game, that row is **updated**, not a second row inserted (there is no unique constraint, so it is matched by `game_id + task_id + status = 'started'`). Games whose app never sent `started` behave as before.
- **`POST /v1/game/:gameId/state`** (new, same auth as `/task`), body `{ type: 'paused' | 'resumed' }`: `paused` sets `paused_at` and increments `pause_count` (no change if already paused); `resumed` clears `paused_at`. Unknown type → 400.
- `POST /:gameId/end` also clears `paused_at`.
- **Workspace read API** (`workspaceService.js`): game list and game detail return `startLocation`, `pausedAt`, `pauseCount`.

### 3.2 App (city-alert)

- **Start location**: sent with the game start (`startGame`) and the race join, when the app already has a position. Geo missions show the distance to the start before the player can begin, so a position normally exists. Missions without location, or with permission denied, send nothing. Nothing waits for GPS: if there is no position, the game starts without one.
- **Task started**: `startTask` sends a `started` task event, with the game stats snapshot including the started count.
- **Pause / resume**: `pauseGame` and `resumeGame` send the state (via `/state`). If there is no `gameId` yet, the existing lazy creation is used; if that fails the event is dropped, as with task events.
- All of it fire-and-forget like the existing calls. Tests: store tests with the backend API mocked (no external calls).

### 3.3 Workspace (city-alert-workspace)

- `lib/api.ts`: optional fields on `Game` / `GameDetail`.
- `GameRouteMap`: a distinct **Start** marker (not numbered, different from task markers) at `startLocation`, popup with time since game start. Not drawn when absent. The map's bounds include it.
- `GameDetail`: a **Paused since HH:MM** badge when `pausedAt` is set, plus pause count; a task with status `started` is shown as "In progress, started N min ago" (the marker already uses the amber "started" colour).
- `GamesList`: same Paused badge in the row.
- **No run, no check on this computer.** Only static `tsc` here; the page is looked at later on the other computer. Existing `*.rej` files in `src/pages` and `src/lib` (e.g. `GameDetail.tsx.rej`) are leftovers of a failed patch and are looked at before editing those files.

## 4. Test Cases / Acceptance Scenarios

- **TC-1:** Start location – Given a geo mission is started with location permission
    - then the game in the workspace has a Start marker at the position the player started from
    {Source: AI/Specify, ID: N/A}
- **TC-2:** Race game – Given a game started through a race join
    - then the Start marker exists for that game too
    {Source: AI/Specify, ID: N/A}
- **TC-3:** Pause – Given an active game, when the player pauses
    - then the workspace shows "Paused since …" for that game
    - and after resume, or after the game ends, the badge is gone and the pause count stays
    {Source: AI/Specify, ID: N/A}
- **TC-4:** Started task – Given a player opens a task and has not finished it
    - then the game shows that task as in progress with its start time
    - and when the task is completed there is one row for it, status `completed`, not two
    {Source: AI/Specify, ID: N/A}
- **TC-5:** Old app, new backend – Given an app version that sends none of the new fields, when it starts a game, plays tasks and ends the game against the new backend
    - then every call succeeds exactly as before, and the workspace shows the game without a Start marker or Paused badge, without an error
- **TC-7:** Bad new field – Given a request with a malformed `startLocation` (not numbers, out of range), the game is still created and the location is simply not stored
    {Source: AI/Specify, ID: N/A}
- **TC-6:** No location – Given location permission is denied or the mission has no location, the game starts normally and the workspace shows no Start marker
    {Source: AI/Specify, ID: N/A}

## 5. Requirements

- **FR-001:** The backend stores the start location sent with the game start or race join (one per game).
- **FR-002:** The backend stores whether a game is paused now (`paused_at`); `pause_count` is kept only because it costs nothing.
- **FR-003:** A `started` task row is converted into the final row when the task ends; no duplicate row per task.
- **FR-003a:** The app sends each event once (no retry, no queue), so `started` and the final event arrive in order in practice. The backend stays light (no transaction, no lock): a `started` that arrives when the task already has a row is ignored, and a `started` event moves only `tasks_started` (never lowers or overwrites completed / failed / points). Two events of one task within milliseconds could in theory leave a duplicate row; accepted.
- **FR-004:** Every new field and event is optional; nothing existing changes for older app versions, and no request is rejected because a new field is missing or invalid.
- **FR-005:** Sending these events never delays or blocks the game; failures are silent (logged only).
- **FR-006:** The workspace shows the Start marker, the Paused badge (detail and list) and in-progress tasks, and renders games without these fields as before.
- **FR-007:** Order of release: backend, workspace, app.

## 6. Decisions

**Decided (2026-11-04):** the carrier for paused / resumed is a small new `POST /v1/game/:gameId/state` with `{ type: 'paused' | 'resumed' }` (the one exception to "no new endpoint"; an old backend answers 404 and the app ignores it). Pause duration and pause history are not needed, only "paused" / "resumed" as the current state. The start location is stored with the game like the other game data. If the app is killed while paused, the game shows "Paused since …" with the last update time, no automatic expiry.

## 7. Out of Scope

- OUT-OF-SCOPE: real player positions along the route (the `location` issue above) - Reason: separate change to what the app sends - Will be addressed in: a later spec if wanted.
- OUT-OF-SCOPE: live (auto-refreshing) workspace view - Reason: not requested - Will be addressed in: not planned.
