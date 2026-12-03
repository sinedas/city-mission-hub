# 007 App Update — Research and Backlog

**Status**: Done — merged into 011 and released in prod2 (`AppUpdateGate`, `url.json` `appUpdate`). Still open there: raise `appUpdate` for prod2 and a language fallback for "what's new" (`specs/005-native-maps/prod2-gaps.md`). (status updated 2026-12-03)

> **Incorporated into [011](../011-security-hardening-race-code/spec.md) on 2026-11-05** (FR-A07, FR-A11–FR-A19; backlog items 12, 14a–14j, 29). Open questions answered there (Round 3): `url.json` only (Q-5), let a running or paused game finish (Q-4), recommended screen on every launch (Q-1), mission-level safety net D-8 in prod2, Android in-app updates not now (Q-3), texts drafted by the agent and approved by the PO (Q-2). Work is tracked in 011 `backlog.md`; this file is kept as research.

Players on an old app build get new mission data their app cannot handle. The
app has no way to tell them to update. Goal: on launch, the app checks whether
its build is still supported and shows a **must update** (blocking) or
**recommended update** (dismissible) screen.

Repo: `city-alert`. Code references checked on branch `reactmap` (2026-10-30);
line numbers may drift, function names are given for stability.

## Incident

Players bought the Soviet Vilnius mission and played it about two months later
on an old build. The mission's matchmaker tasks were missing for them.

- Matchmaker added to the app 2026-07-16 (`city-alert` `0c8ab72`), first
  matchmaker tasks in data 2026-07-17, in the Soviet mission
  (`v1/tasks/soviets3_extended.json`) 2026-08-08 (`city-alert-data` `6977b79`).
- An old build fetches the new mission JSON but does not know the type: the task
  is either not loaded (builds that did not read `_extended`) or falls through to
  the text answer input (`components/task/TaskContentRenderer.tsx`, `default:`).
- The exact build the players had is unknown.

## How it works today

- **OTA (EAS Update)** — `app.config.js` `updates.checkAutomatically: 'ON_LOAD'`,
  `runtimeVersion.policy: 'nativeVersion'`; the app checks in `app/index.tsx`
  (OTA effect) only when no game is active, with `OTA_CHECK_TIMEOUT_MS = 3_000`
  (`constants/gameDefaults.ts`). An OTA update reaches only builds with the same
  native version, so it cannot fix older builds.
- **`url.json`** — fetched by `services/dataSync.ts` on every sync (after the OTA
  check, `otaCheckDone`). No version field; `remoteMissionVersions` only decides
  whether to fetch a mission or use the bundled copy (`services/missionLoader.ts`
  `loadMission`).
- **Versions** — `app.config.js`: `version = '1.0.31'`, `versionCode = 140`, used
  as iOS `buildNumber` and Android `versionCode` (same number on both platforms).
  `expo-application` is installed (`utils/sentry.ts` reads
  `nativeApplicationVersion`).
- **Store links** — `APP_STORE_ID = '6758624867'`, `ANDROID_PACKAGE =
  'eu.cityalert.app'` in `app/challenge/end/[id].tsx` (rate-the-app).
- **Backend** — `services/gameStatsApi.ts` sends `appVersion: '1.0.0'`
  (hard-coded, TODO), so the backend cannot tell how many games run on old builds.

## Decisions (proposed 2026-10-30)

- **D-1** Launch check driven by `url.json`, per platform:
  ```json
  "appUpdate": {
    "ios":     { "minBuild": 140, "recommendedBuild": 145 },
    "android": { "minBuild": 140, "recommendedBuild": 145 }
  }
  ```
  - build < `minBuild` → **must update**: full screen, one button to the store,
    cannot be closed.
  - build < `recommendedBuild` → **recommended update**: "Update" / "Later".
- **D-2** Compare the native **build number** (`Application.nativeBuildVersion`),
  not the version string: one integer, no semver parsing. Per platform because
  App Store review delays iOS.
- **D-3** OTA first (as today); the version check runs after it, so a fix that
  ships over OTA never sends anyone to the store.
- **D-4** Offline: keep the last received `appUpdate` (AsyncStorage) and decide on
  it; never received → do not block.
- **D-5** Never interrupt an active game: during a game the screen waits until the
  game ends (or the next launch without a game).
- **D-6** No check in `__DEV__`.
- **D-7** Raise `minBuild` only once the build is live in **both** stores (release
  checklist step), otherwise players are sent to a store without the update.
- **D-8** Mission-level check (later, safety net): the app knows its supported task
  types; a mission with an unknown type shows "needs a newer app" on the mission
  screen and before the game starts, and an unknown task type shows the same
  instead of the text input. Covers a forgotten `minBuild` bump.

Limitation: works only from the first build that contains the check. Builds in
use today cannot be forced — ship it in the next big release.

## Open questions

- **Q-1** How often to show the recommended screen: once per `recommendedBuild`,
  or again after N days?
- **Q-2** Texts (LT/EN): title, body, buttons. Must-update body could name the
  reason ("new task types") or stay generic.
- **Q-3** Android Play In-App Updates (system update sheet without leaving the
  app) — new native dependency; iOS has no equivalent. Later?
- **Q-4** Must update while a game is PAUSED: block, or let the player finish first?
- **Q-5** Is `url.json` the right place, or a backend endpoint (`/v1/app/config`)?
  `url.json` needs no deploy and is already fetched; backend could vary by user.

## Backlog

1. **Launch check (D-1…D-7)** — read `appUpdate` from `url.json`, persist it,
   compare with the build, show the must / recommended screen; store links
   shared with the end screen. Unit tests for the decision (build, config,
   platform, active game, offline). Complexity MEDIUM.
2. **Send the real app version and build to the backend** — replace the hard-coded
   `appVersion: '1.0.0'` in `services/gameStatsApi.ts`, to see how many games run
   on old builds before raising `minBuild`. Complexity LOW.
3. **Mission-level safety net (D-8)** — supported task types list, mission screen
   + game start check, unknown task type screen instead of the text input.
   Complexity MEDIUM.
4. **Release checklist** — step "raise `minBuild` / `recommendedBuild` after both
   stores are live" (D-7).
5. **Android in-app updates** — per Q-3.
