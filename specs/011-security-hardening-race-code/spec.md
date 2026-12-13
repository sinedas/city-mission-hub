# Security Hardening, Minimum App Version and New Race Code Specification

**Feature Branch**: `011-security-hardening-race-code`
**Created**: 2026-11-05
**Status**: Live (backend security done) — S1 1–5, 5b and S3 19–23, 25, 26 deployed (backend pushed to `prod` 2026-12-08, migrations 29–31 applied, unit + integration in CI and e2e green); app side (S2: 7-character code input, identity headers, update gate, R8) in the stores with prod2 1.0.61 (161). Left: website success page text (27), ops checks 6–7 (owner), S4 29–31 later in a separate spec. (status updated 2026-12-08)
**Priority**: High
**Input**: User description: "Security question: knowing the apiKey, can someone read other players' photos, and what else can be read? Then: prioritise backend fixes for today; force players onto the new app version (prod2 release with native maps) by switching race codes to 7 characters; fold in R8 (spec 004) and the launch update check (spec 007); send the real app version on game start so it is visible in city-alert-workspace. Work iteratively from a separate backlog." Follow-up (2026-11-05): "incorporate `specs/007-app-update/research.md`: have a minimum version requirement and force the user to update."

Iteration order and status are tracked in [backlog.md](./backlog.md). This spec defines WHAT and WHY; the backlog defines the order.

---

## 1. Primary User Story

As a **player**, I want **my mission and race photos, game history and results to be visible only to me and the people I play with**, so that **strangers cannot browse or change my data just because they extracted a key from the app**.

As the **app publisher**, I want **every player who buys or receives a race code to be on the new app version**, so that **the backend can enforce stricter checks without breaking anyone, and so that future releases can force an update**.

As the **app publisher**, I want **to set a minimum supported app build and have every player below it see a blocking update screen**, so that **players never run mission content their build cannot handle (spec 007 incident) and security checks can eventually apply to everyone**.

As a **player on an outdated build**, I want **to be told clearly that I must or should update, without losing a game in progress**, so that **I can update and keep playing**.

As the **app publisher**, I want **to see which app version each game was played on in the workspace**, so that **I know how many players are still on old builds before raising the minimum**.

---

## 2. Details

**Problem:** The only gate in front of most player-facing backend endpoints is a shared API key. That key is a literal in the mobile app bundle and is therefore public to anyone who unpacks the app. Several endpoints return or change data identified only by an ID, without checking who is asking. Players can play without signing in, so many of them are identified only by a device ID.

**Security findings (verified in code, 2026-11-05):**

| ID | Finding | Impact | Source |
|----|---------|--------|--------|
| SEC-01 | API key is hard-coded in the app (`'dev-test-key-12345'`), and the backend falls back to the same value when the env variable is missing. The production key is therefore effectively public | All findings below are reachable by anyone | `city-alert/constants/gameDefaults.ts` `API_CONFIG.apiKey`; `city-alert-backend/src/server.js:27` |
| SEC-02 | Race lookup by code returns the race ID for any race, joinable or not. Codes are 6 digits (900 000 combinations), `Math.random()`, no rate limiting. Race ID opens race photos (all teams, signed URLs) and race leaderboard (team names, points, game IDs) | Enumerate codes → photos of every race in the last 7 days | `raceRoutes.ts` `GET /:raceCode`; `raceService.ts#getRaceByCode()`, `#getRacePhotos()`, `#getRaceLeaderboard()`; `raceCodeGenerator.ts#generateRandomCode()` |
| SEC-03 | Game photos are returned for any game ID; only the UUID format is checked | Combined with SEC-04 → photos of any listed game | `gameController.ts#getPhotos()` |
| SEC-04 | Other players' game IDs are exposed: mission leaderboard (`firstPlace` + 3-row window), game history leaderboard context, race leaderboard (all participants), race photos | Feeds SEC-03 and SEC-05; closed for all games by FR-C07 | `gameStatsService.ts#buildLeaderboardContext()`, `#getMissionLeaderboard()`; `raceService.ts#getRaceLeaderboard()` |
| SEC-05 | Game end, task log, game state and rate-prompt endpoints accept any game ID without an owner check | Scores and leaderboards can be tampered with; mitigated by FR-C07 (no source of other players' game IDs), owner check FR-C08 dropped 2026-12-08 | `gameRoutes.ts` `/:gameId/end`, `/task`, `/state`, `/rate-prompt` |
| SEC-06 | Mock sign-in is open on the shared dev+prod backend. With a victim's device ID it moves the victim's games and races to the shared mock account; if the mock account did not exist, it takes over the victim's anonymous account | Data theft/loss; anyone can obtain the shared mock account token | `authController.ts#authMock()`; `authService.ts#migrateGamesAndRacesToNewUserId()` |
| SEC-07 | Admin IP whitelist reads the first `X-Forwarded-For` value, which the client controls | IP whitelist bypass; only the admin password remains | `adminAuth.js#getClientIP()` |
| SEC-08 | No rate limiting anywhere (including admin Basic Auth and photo validation) | Brute force of race codes and admin password; AI cost abuse | `server.js` (no limiter) |
| SEC-09 | Anonymous sign-in returns a full token for any device ID; game history and race history accept a device ID header | Knowing a device ID = being that player | `authController.ts#authAnonymous()`; `getUserId.ts#getDeviceId()` |
| SEC-10 | Photo validation job status/result return the result (incl. transformed photo URL) for any job ID | Low: job IDs are UUIDs; only if leaked | `photoController.ts#getStatus()`, `#getResult()` |

**Not affected:** subscription and `/auth/me` require a valid user token; admin endpoints use IP whitelist + Basic Auth, not the API key. Photos older than the retention period (7 days, `PHOTO_RETENTION_DAYS`) are not returned by the API.

**App behaviour that constrains the fix (prod 1.0.26 and prod2 1.0.37, verified 2026-11-05):**
- Sign-in is optional. Without sign-in the app sends no user token.
- The device ID header is sent on: game history, game photos, race history, race create, race join. It is **not** sent on: race info by code, race leaderboard, race photos, game end/task/state/rate-prompt, mission leaderboard.
- A game's owner device ID is stored at game start from the same device ID the app later sends with game photos (`store/useGameStore.ts` `getOrCreateUserId()`).
- The race code input strips everything except digits and keeps the first 6 (`components/RaceCodeCard.tsx` `handleCodeChange`), and submits only when the length is 6.
- The race ID from race info is used only after the race is confirmed joinable (`RaceCodeCard.tsx`: returns early on `ended`, `scheduled`, `!canJoin`).
- Game start sends `appVersion: '1.0.0'` (hard-coded); the workspace already shows `app_version` on game detail.
- There is no launch update check; old builds cannot be forced to update (spec 007).

**Minimum version (incorporated from spec 007, 2026-11-05):** Players bought the Soviet Vilnius mission and played it about two months later on an old build; the mission's matchmaker tasks were missing for them, because an old build does not know new task types (task not loaded, or shown as a text answer). OTA updates reach only builds with the same native version, so they cannot fix older builds. The app has no way to tell players to update. `url.json` is already fetched on every sync and needs no deploy to change. Source: `city-mission-hub/specs/007-app-update/research.md` (decisions D-1 to D-8, verified on branch `reactmap` 2026-10-30). The check works only from the first build that contains it, so prod2 must carry it.

**Forced-update approach:** prod2 introduces the minimum-version check for all future releases. For players already on old builds (who cannot be forced), the new race code format does the forcing: the new app accepts a race code format that old apps cannot submit. Once the new app has been in the stores for a few days, the backend issues only new-format codes for purchases. Anyone with a new code must update. Because only new apps can join new-format races, the backend can enforce strict checks on those races immediately, while old races and old apps keep today's behaviour.

**Requirement Conflicts:** Requirement conflict check completed (2026-11-05) against `city-mission-hub/specs/001-010` and workspace `specs/001-009`:
- **004 FR-007** (R8 must ship as a separate release with no other changes) conflicts with FR-A10. Resolution: 004 FR-007 updated on 2026-11-05 to allow shipping in the prod2 release with an R8 on/off staging comparison (see 004 Clarifications).
- **Workspace `specs/003-force-signin-and-race-code`** describes "a 6-digit race code" in a user story. Not a requirement conflict (narrative); legacy 6-digit codes stay valid (FR-A01).
- **Workspace `specs/006-mission-leaderboard-scores`** contract shows `gameId` on every leaderboard row. FR-C07 keeps the field but changes its value for other players' rows. The 006 contract must be annotated when FR-C07 is implemented.
- **007 app-update**: incorporated (2026-11-05). Decisions D-1 to D-8 carried over as FR-A07, FR-A11 to FR-A18; open questions Q-1, Q-3, Q-4, Q-5 answered in Clarifications Round 3 (Q-1 answered differently from 007's options: recommended screen on every launch). 007 research.md now points here; 011 is the source of truth.

---

## 3. Workflow

**Business Workflow:**
- **Stage 1 — Backend, today (no app change, no breakage for prod 1.0.26 / prod2):** close the photo paths (SEC-02 for finished races, SEC-03), close the mock sign-in abuse (SEC-06), fix the admin IP check (SEC-07), add rate limiting (SEC-08). Check photo storage cleanup.
- **Stage 2 — App release prod2 (together with 005 native maps):** new race code format, device ID and app version on every request, real app version on game start, clear "not allowed" message, launch update check with must / recommended update screens and a mission-level "needs a newer app" safety net, R8 (004).
- **Manual step (product owner, whenever needed):** edit `minBuild` / `recommendedBuild` in `url.json`; advisable only after the build is live in that platform's store.
- **Stage 3 — Backend, a few days after prod2 is live in both stores:** new-format codes for purchases and for race creation from new apps; strict participation check for new-format races; other players' game IDs hidden everywhere (FR-C07); purchase email and payment success page tell buyers to update.
- **Stage 4 — Later, when old-build traffic is low:** raise the minimum supported build (007), strict checks for everyone, remove device-ID-only identity.

**Test Cases / Acceptance Scenarios:**
- **TC-1:** Finished race not discoverable by code - Given a race whose join window has closed, when its code is looked up
    - then the response does not contain the race ID
    - and the prod and prod2 apps still show "race ended" for that code
    {Source: Conversation 2026-11-05, ID: SEC-02}
- **TC-2:** Joinable race still works - Given a joinable race, when a player on prod 1.0.26 enters its code
    - then the player joins and starts the mission as today
    {Source: AI/Specify, ID: SEC-02}
- **TC-3:** Own game photos - Given a game started on device D (not signed in), when game photos are requested with device D's ID
    - then the photos are returned
    {Source: Conversation 2026-11-05, ID: SEC-03}
- **TC-4:** Own game photos, signed in - Given a game linked to signed-in user U, when game photos are requested with U's token from another device
    - then the photos are returned
    {Source: AI/Specify, ID: SEC-03}
- **TC-5:** Someone else's game photos - Given game G owned by device D, when game photos are requested with the API key only, or with another device ID, or another user's token
    - then the response is "not found" and no photo URL is returned
    {Source: Conversation 2026-11-05, ID: SEC-03}
- **TC-6:** Mock sign-in for an allowed device - Given a device ID on the mock allowlist, when mock sign-in is requested
    - then a mock account token is returned
    - and no games or races of any device are moved
    {Source: Conversation 2026-11-05, ID: SEC-06}
- **TC-7:** Mock sign-in for any other device - Given a device ID not on the allowlist, or an empty allowlist, when mock sign-in is requested
    - then the request is refused and nothing changes
    {Source: Conversation 2026-11-05, ID: SEC-06}
- **TC-8:** Admin IP spoofing - Given a client whose real IP is not whitelisted, when it calls the admin API with a forged forwarded-for header naming a whitelisted IP
    - then access is refused
    {Source: Conversation 2026-11-05, ID: SEC-07}
- **TC-9:** Race code brute force - Given one client, when it looks up many race codes in a short time
    - then lookups above the limit are refused with "too many requests"
    - and a normal player joining one race is never limited
    {Source: Conversation 2026-11-05, ID: SEC-08}
- **TC-10:** New code on prod2 - Given a 7-character code (5 digits + 2 letters), when it is typed or pasted in lower or upper case
    - then prod2 accepts it and joins the race
    {Source: Clarification R1, ID: Q1}
- **TC-11:** New code on an old app - Given a 7-character code, when it is typed or pasted in prod 1.0.26
    - then the join button stays disabled (5 digits remain after stripping letters)
    {Source: Clarification R1, ID: Q1}
- **TC-12:** Legacy code on prod2 - Given an existing 6-digit code, when it is entered in prod2
    - then prod2 accepts it and behaves as today
    {Source: Conversation 2026-11-05, ID: legacy codes}
- **TC-13:** App version visible - Given a game started on prod2, when it is opened in the workspace game detail
    - then the real app version and build number are shown (not `1.0.0`)
    {Source: Clarification R1, ID: Q2}
- **TC-14:** Must update - Given `url.json` sets the platform's `minBuild` above the installed build, and no game is active, when the app starts
    - then a full-screen update screen with one store button is shown
    - and it cannot be closed or skipped (back button / gesture does nothing)
    {Source: 007 D-1, ID: FR-A11}
- **TC-14a:** Recommended update - Given the installed build is at or above `minBuild` but below `recommendedBuild`, when the app starts
    - then an update screen with "Update" and "Later" is shown
    - and after "Later" the app continues normally
    - and the screen is shown again on the next launch
    {Source: Clarification R3, ID: Q3}
- **TC-14b:** Up to date - Given the installed build is at or above `recommendedBuild`, when the app starts
    - then no update screen is shown
    {Source: 007 D-1, ID: FR-A11}
- **TC-14c:** Active or paused game - Given a game is in progress or paused and the build is below `minBuild`, when the app starts or the check runs
    - then no update screen interrupts the game
    - and the must-update screen is shown as soon as the game ends (or on the next launch without a game)
    {Source: Clarification R3, ID: Q2}
- **TC-14d:** Offline - Given the device is offline at launch, when the app starts
    - then the decision uses the last received update rule
    - and if no rule was ever received, nothing is blocked
    {Source: 007 D-4, ID: FR-A14}
- **TC-14e:** Per platform - Given `minBuild` is raised for Android only, when an iOS player with the same build starts the app
    - then the iOS player is not blocked
    {Source: 007 D-2, ID: FR-A12}
- **TC-14f:** OTA first - Given an OTA update is available for the installed native build, when the app starts
    - then the OTA check runs before the update check, and the update check uses the result after OTA
    {Source: 007 D-3, ID: FR-A13}
- **TC-14g:** Development - Given a development build, when the app starts
    - then no update check runs
    {Source: 007 D-6, ID: FR-A16}
- **TC-14h:** Unknown task type - Given a mission's extended JSON contains a task type this build does not support, when the player starts the mission
    - then the task is left out and the base mission plays normally (existing filter, `services/missionLoader.ts#finalizeTasks()`)
    {Source: product owner 2026-11-05; FR-A18 dropped}
- **TC-15:** Not allowed message - Given prod2 requests photos of a race the player did not join, when the backend refuses
    - then the app shows a clear message instead of an empty or broken screen
    {Source: AI/Specify, ID: FR-A05}
- **TC-16:** R8 attribution - Given two staging builds from the same commit, one with R8 and one without, when TC-1 to TC-10 of spec 004 and the native map checks are run on both
    - then any failure seen only in the R8 build is attributed to R8
    {Source: Clarification R1, ID: Q3}
- **TC-17:** Purchased code is new format - Given Stage 3 is deployed, when a race code is bought (Montonio or Paysera)
    - then the code has the new format and the email tells the buyer to update the app
    {Source: Conversation 2026-11-05, ID: forced update}
- **TC-18:** Old app creates a race after Stage 3 - Given prod 1.0.26, when it creates a race
    - then it receives a legacy 6-digit code and the race works as today
    {Source: Clarification R2, ID: Q1}
- **TC-19:** Strict check on new-format race - Given a new-format race, when its photos or leaderboard are requested by someone who neither played in it nor created it
    - then the request is refused
    - and participants (by device ID or user token) and the creator still see them
    {Source: Conversation 2026-11-05, ID: SEC-02}
- **TC-20 (dropped 2026-12-08 with FR-C08):** Strict owner check on new-app game - Given a game started by prod2 or newer, when end/task/state/rate-prompt is sent by someone other than its owner
    - then it is refused and the game is not changed
    {Source: AI/Specify, ID: SEC-05}

**Edge Cases:**
- Game started with device ID `'unknown'` (device ID unavailable): owner check by device ID cannot match; only a signed-in owner sees the photos. Accepted (rare).
- Player signs in after playing: the game's owner device ID still matches the same device, so photos stay visible.
- Several teams on one venue Wi-Fi, or many unrelated players behind one mobile carrier IP (CGNAT), share an IP: limits count only failed lookups / failed admin logins, so normal play never counts towards them.
- Race code collision: the generator checks only active/scheduled races while codes are unique across all races, so a new code equal to a finished race's code fails to save. Stage 3 generator must check all races.
- A 7-character code pasted with spaces or dashes: prod2 ignores separators.
- Ambiguous letters O/I/L are never generated; prod2 may still accept them as typed and normalise case.
- prod2 before Stage 3: no new-format codes exist yet; prod2 must work fully with legacy codes.
- Mock allowlist empty or unset: mock sign-in is refused (secure default). The allowlist must be set before Stage 1 is deployed, or Expo Go sign-in stops working.
- Old app user receives a new code: cannot submit it; the purchase email tells them to update.
- Gifted legacy codes: remain valid indefinitely.
- Photos older than retention: never returned, regardless of these changes.
- `minBuild` raised before the build is in the store: players are sent to a store without the update. The product owner raises values manually (FR-A17); per-platform values allow raising Android and iOS separately.
- Malformed or missing `appUpdate` block in `url.json`: treated as "no rule"; nothing is blocked.
- Store page cannot be opened (no store app): the must-update screen stays; the button retries.
- Player on an older build has a downloaded mission with an unknown task type: the task is left out, the base mission plays (TC-14h).

---

## 4. Requirements

**Requirement Documents:**
- Security analysis in the conversation of 2026-11-05 (findings SEC-01 to SEC-10 above)
- `city-mission-hub/specs/004-android-r8-optimization/spec.md`
- `city-mission-hub/specs/007-app-update/research.md`

**Functional Requirements — Stage 1, backend today:**
- **FR-B01**: Race lookup by code MUST NOT return the race ID when the race cannot be joined. All other fields stay unchanged. {Source: Conversation, ID: SEC-02}
- **FR-B02**: Game photos MUST be returned only when the requester is the game owner: the user token matches the game's linked user, or the device ID header matches the game's owner device ID. Otherwise the response MUST be "not found" with no photo data. {Source: Conversation, ID: SEC-03}
- **FR-B03**: Mock sign-in MUST NOT move games or races between accounts. {Source: Conversation, ID: SEC-06}
- **FR-B04**: Mock sign-in MUST NOT convert an existing anonymous account into the mock account; if the mock account does not exist it MUST be created fresh. {Source: Conversation, ID: SEC-06}
- **FR-B05**: Mock sign-in MUST be allowed only for device IDs on a configurable allowlist; an empty or missing allowlist MUST refuse all requests. The endpoint stays available on the shared dev+prod backend. {Source: Clarification (shared backend), ID: SEC-06}
- **FR-B06**: The admin IP whitelist MUST use the client IP as determined by the trusted proxy chain, not the first client-supplied forwarded-for value. {Source: Conversation, ID: SEC-07}
- **FR-B07**: The backend MUST rate-limit per client IP, counting **only failed requests**: race lookups by code that find no race (default 20 per minute) and failed admin authentications (default 10 per 15 minutes). Successful requests MUST NOT count. There is no limit on overall traffic or photo validation. Limits MUST be configurable without a code change. Requests above a limit MUST receive "too many requests". {Source: Clarification R1 Q4, R4 Q1–Q2}
- **FR-B08**: Photo originals storage MUST delete objects after the retention period promised in the privacy policy (7 days). To be verified; changed only if missing. {Source: Conversation, ID: retention}

**Functional Requirements — Stage 2, app release prod2:**
- **FR-A01**: The race code input MUST accept the new format (7 characters: 5 digits and 2 letters in any positions, case-insensitive, separators ignored) and legacy 6-digit codes. {Source: Clarification R1, ID: Q1}
- **FR-A02**: The race code input MUST offer a keyboard that allows letters and MUST show letters in upper case. {Source: AI/Specify}
- **FR-A03**: Every backend request MUST carry the device ID, including race info, race leaderboard, race photos, game end/task/state/rate-prompt and mission leaderboard. {Source: Conversation, ID: SEC-02, SEC-05}
- **FR-A04**: Every backend request MUST identify the app version and native build number. {Source: Conversation, ID: forced update}
- **FR-A05**: When the backend refuses a request as "not allowed", the app MUST show a clear, translated message (LT/EN) and MUST NOT show an empty or broken screen. {Source: AI/Specify}
- **FR-A06**: Game start MUST send the real app version and build number (e.g. `1.0.38 (147)`), so the workspace game detail shows it. No workspace change. {Source: Clarification R2, ID: Q3}
- **FR-A07**: On launch the app MUST check whether its build is still supported, using an update rule published in `url.json` with, per platform, a minimum build and a recommended build. `url.json` is the only source; the backend does not enforce versions. {Source: Clarification R1 Q2, R3 Q1; 007 D-1, Q-5}
- **FR-A11**: Build below the platform's minimum → a full-screen **must update** screen with one store button; it cannot be closed. Build at or above the minimum but below the recommended → a **recommended update** screen with "Update" and "Later", shown on **every launch** until the player updates. {Source: 007 D-1; Clarification R3, ID: Q3}
- **FR-A11a**: "Update" MUST open the app's store page and MUST NOT close the app (the system replaces it on install). Returning from the store without updating MUST show the same screen again; only "Later" closes the recommended screen, until the next launch. If the store page cannot be opened, the screen MUST stay. {Source: product owner 2026-11-05}
- **FR-A12**: The comparison MUST use the native build number (one integer per platform), not the version string, with separate values for Android and iOS. {Source: 007 D-2}
- **FR-A13**: The over-the-air update check MUST run first; the update check runs after it, so a fix delivered over the air never sends anyone to the store. {Source: 007 D-3}
- **FR-A14**: The last received update rule MUST be kept on the device and used when offline; if no rule was ever received, nothing is blocked. {Source: 007 D-4}
- **FR-A15**: An update screen MUST NOT interrupt a game in progress or paused; it is shown when the game ends, or on the next launch without a game. The game's result screens count as part of the game: the screen appears once the player leaves them (2026-11-05). {Source: 007 D-5; Clarification R3, ID: Q2}
- **FR-A16**: Development builds MUST NOT run the update check. {Source: 007 D-6}
- **FR-A17**: The minimum and recommended builds are changed manually by the product owner, by editing `url.json`, each time. No automation, no tooling. Guidance (not enforced): raise a value only after that build is live in the platform's store. {Source: 007 D-7; Clarification R3, ID: Q5}
- **FR-A18** *(dropped 2026-11-05, product owner: unknown task types are already filtered out by `services/missionLoader.ts#finalizeTasks()`; the update screens cover the rest; new task types ship in the extended mission JSON on purpose, so older builds play the base mission)*: The app MUST know which task types it supports. A mission containing an unknown task type MUST show "needs a newer app version" with a store button on the mission screen and MUST NOT start; an unknown task reached anyway MUST show the same message instead of the text answer input. {Source: 007 D-8; Clarification R3, ID: Q4}
- **FR-A19**: Store links on the update screens MUST be the same as the ones used by the end-screen rate-the-app (one shared definition). {Source: 007 backlog 1}
- **FR-A08**: Android release builds MUST meet spec 004 FR-001 to FR-006 and FR-008 to FR-010 (shrinking, optimisation, obfuscation, resource removal, mapping upload, internal track, staged rollout). {Source: Clarification R1, ID: Q3}
- **FR-A09**: Before release, two staging builds from the same commit MUST be produced, one with R8 and one without, and both MUST pass spec 004 TC-1 to TC-10 plus the native map checks. {Source: Clarification R1, ID: Q3}
- **FR-A10**: The API key stays as it is in this release. {Source: Clarification R2, ID: Q2}

**Functional Requirements — Stage 3, backend after prod2 rollout:**
- **FR-C01**: Stored race codes MUST hold 7 characters (races, Montonio orders, Paysera orders). Requires approval of the database schema change. {Source: Conversation, ID: forced update}
- **FR-C02**: Codes for purchased races (Montonio, Paysera) MUST always use the new format. {Source: Conversation, ID: forced update}
- **FR-C03**: Race creation from an app that identifies itself as prod2 or newer MUST get a new-format code; from an app that does not identify itself MUST get a legacy 6-digit code. {Source: Clarification R2, ID: Q1}
- **FR-C04**: New-format codes MUST use 5 digits and 2 letters in random positions, MUST NOT use O, I or L, and MUST be unique across all races (not only active ones). {Source: Clarification R1, ID: Q1}
- **FR-C05**: Race lookup and join MUST accept both formats, case-insensitively. {Source: Conversation}
- **FR-C06**: For new-format races, race photos and race leaderboard MUST be returned only to participants (by user token or device ID) and to the race creator. Legacy races keep today's behaviour. {Source: Conversation, ID: SEC-02}
- **FR-C07**: Mission leaderboard, game history leaderboard context, race leaderboard and race photos MUST NOT expose other players' real game IDs; each other player's row MUST carry a stable substitute identifier (a short hash of the game ID, computed in the response; no schema change, no app change). The requester's own row and own game ID stay real. Applies to all games and races, old and new. {Source: Conversation 2026-11-05, extended 2026-12-08, ID: SEC-04, SEC-05}
- ~~**FR-C08**: For games started by prod2 or newer (by recorded app version), game end, task log, game state and rate-prompt MUST be accepted only from the game owner. Older games keep today's behaviour.~~ **Dropped 2026-12-08**: replaced by FR-C07 (game IDs are random UUIDs; with no source of other players' IDs they cannot be targeted). {Source: AI/Specify, ID: SEC-05}
- **FR-C09**: Game end MUST NOT change a game that has already ended. To be verified against current behaviour first. {Source: Conversation, ID: SEC-05}
- **FR-C10**: The purchase email and payment success page MUST tell buyers that the code works only in the latest app version and how to update. Text written by the product owner. {Source: Conversation, ID: forced update}

**Feature-Specific Non-Functional Requirements (NFRs):**
- **NFR-001**: Stage 1 MUST NOT change behaviour for prod 1.0.26 or prod2 users in any legitimate flow (TC-2, TC-3, TC-4).
- **NFR-002**: After Stage 1, finding one joinable race by guessing legacy codes MUST take a single client days of continuous guessing on average (20 failed lookups per minute ≈ 28 800 per day; with about 10 joinable races at a time ≈ 90 000 guesses per hit ≈ 3 days). Finished races are not discoverable at all (FR-B01).
- **NFR-003**: After Stage 3, the new code space MUST be at least 1 000 times larger than the legacy one (about 1.4 billion vs 900 000).
- **NFR-004**: No legitimate player at a crowded event (many teams on one IP) MUST hit a rate limit during normal play.

**Out of Scope:**
- **API key rotation and removal of the backend fallback key** - Decided 2026-11-05: no change now. A new key would be just as extractable; app age is tracked by version instead.
- **Requiring a user token for everyone (anonymous token on launch)** - Needed to fully solve SEC-09, but breaks old apps. Will be addressed in: Stage 4, separate spec.
- **Photo validation job status/result owner check (SEC-10)** - Low risk (UUID). Will be addressed in: Stage 4 together with token-only identity.
- **Workspace changes for app version (list column, filter)** - Decided 2026-11-05: game detail is enough.
- **Backend version enforcement (426 for old builds)** - Decided 2026-11-05: `url.json` is the only source of the update rule.
- **Android in-app updates (Play system update sheet)** - Decided 2026-11-05: not in prod2; new native dependency, no iOS equivalent. Will be addressed in: a later release if needed (007 Q-3).
- **iOS code optimisation** - Android-only Play Console requirement (spec 004).

---

## 5. Deferred Decisions

- **Item:** Rate limit on photo validation (AI cost) - **Rationale:** would have to count successful requests, and many teams behind one carrier IP (CGNAT) or venue Wi-Fi would hit it - **Resolution phase:** only if AI cost abuse is observed
- **Item:** How the app identifies its version to the backend (single build number or version + build) and the minimum build that counts as "prod2 or newer" - **Rationale:** build number is known only at release time - **Resolution phase:** Stage 2 implementation
- **Item:** Update screen and "needs a newer app" texts, LT/EN (007 Q-2) - **Rationale:** agent drafts generic texts (no reason named), product owner approves - **Resolution phase:** Stage 2 implementation
- **Item:** First `minBuild` / `recommendedBuild` values - **Rationale:** prod2 build number is known only at release; values are raised per FR-A17 - **Resolution phase:** after prod2 is live in both stores
- **Item:** When to start Stage 3 and Stage 4 - **Rationale:** depends on store review and old-build share seen in the workspace - **Resolution phase:** after prod2 release
- **Item:** Purchase email and success page wording (LT/EN) - **Rationale:** product owner writes it - **Resolution phase:** Stage 3
- **Item:** Play Console optimisation deadline - **Rationale:** shown only in Play Console (spec 004) - **Resolution phase:** Stage 2 planning

---

## 6. Definition of Done

- Stage 1: FR-B01 to FR-B08 implemented, unit and integration tests written, TC-1 to TC-9 verified on the shared backend; mock allowlist set before deploy
- Stage 2: FR-A01 to FR-A16, FR-A19 implemented and tested; TC-10 to TC-16 (incl. TC-14a to TC-14h) pass on staging and internal testing builds; prod2 live in both stores
- Stage 3: FR-C01 to FR-C10 (except dropped FR-C08) implemented and tested; TC-17 to TC-19 verified; spec 006 contract annotated for FR-C07
- Project memory updated: backend constitution (auth model, rate limits, mock allowlist, race code format), architecture (security section)
- Changelog entries in `city-alert` and `city-alert-backend`

---

## 7. Solution Overview

The fix is staged so that no player on a current app loses anything. First the backend closes the paths that leak photos without needing any app change: finished races are no longer discoverable by code, game photos are shown only to the device or account that played the game, mock sign-in can no longer move other players' data, the admin IP check can no longer be fooled, and brute force is throttled.

Then the big prod2 release carries everything the backend will need later: the app always says which device and which version it is, understands a longer race code that old apps cannot enter, and ships with Android code optimisation. It also becomes the last release that cannot be forced: from prod2 on, a minimum build published in `url.json` puts a blocking update screen in front of anyone below it (never in the middle of a game), a recommended build shows a skippable reminder on every launch, and a mission with task types the app does not know says "needs a newer app" instead of breaking. Its real version appears in the workspace so the team can watch adoption.

A few days after release, purchased codes switch to the new format. Buyers must update, and because only the new app can join new-format races, those races and new-app games get strict "participants and owners only" checks straight away. Older races and older apps keep working as before until their share is small enough to tighten everything.

---

## 8. Key Entities

**Race code:** what players type to join a race
- **Purpose:** join a race; after Stage 3 also marks which races get strict checks
- **Key attributes:** format (legacy 6 digits / new 7 characters), race, purchase order (if bought)
- **Relationships:** one race; optional Montonio or Paysera order

**Game:** one team's play of a mission
- **Purpose:** results, photos, leaderboard
- **Key attributes:** owner device ID, linked user (if signed in), app version and build at start, race (optional), status
- **Relationships:** belongs to a race (optional); has task attempts and photos

**Update rule:** published in `url.json` (`city-alert-data`)
- **Purpose:** tells every app from prod2 on whether it must or should update
- **Key attributes:** per platform (Android, iOS): minimum build, recommended build
- **Relationships:** compared with the app's native build number; last received copy kept on the device

**Supported task types:** list built into each app build
- **Purpose:** detect missions the build cannot play (FR-A18)
- **Relationships:** compared with the task types of a mission

**Mock allowlist:** device IDs allowed to use mock sign-in
- **Purpose:** keep Expo Go development working on the shared backend without exposing mock sign-in
- **Key attributes:** device IDs (configuration, not data)

---

## 9. UX Considerations

**User Interface Context:**
- **Primary user actions:** enter a race code; update the app from the must / recommended screen or tap "Later"; see "needs a newer app" on a mission; see "not allowed"
- **User journey touchpoints:** race tab code card; app launch (after OTA); end of a game (deferred must-update screen); mission screen and task screen (unknown task type); race photos gallery; purchase email; payment success page
- **Accessibility needs:** code input readable by screen readers; messages translated LT/EN
- **Usability considerations:** a code must be easy to read out loud: no O/I/L, upper case display, separators ignored; an old app must not silently take a new code to the wrong race (hence fewer than 6 digits)

---

## 10. Integration Context

**External Systems:**
- **Google Play / App Store:** distribution of prod2; staged rollout (004); store pages opened from the update screens (`APP_STORE_ID = '6758624867'`, `ANDROID_PACKAGE = 'eu.cityalert.app'`)
- **`city-alert-data` `url.json`:** update rule published by committing to the data repo branch the apps read (fetched from raw GitHub with a cache buster on every sync); no deploy needed
- **Montonio / Paysera:** purchased race codes switch to the new format in Stage 3; purchase emails carry update instructions
- **Google Cloud Storage:** photo originals; retention cleanup verified (FR-B08)
- **Google Cloud Run:** client IP as seen through its proxy chain (FR-B06, FR-B07)
- **Sentry:** obfuscation mapping upload (004)

**Integration Constraints:**
- Rate limits are per backend instance; with several Cloud Run instances the effective limit is multiplied. Acceptable for the purpose (making enumeration impractical).

---

## 11. Feature-Specific Constraints

**FC-1:** Shared backend for development and production
- **Description:** Expo Go development and production apps use the same backend.
- **Impact:** mock sign-in cannot be disabled; it is restricted by allowlist (FR-B05).

**FC-2:** Old apps cannot be changed or forced
- **Description:** prod 1.0.26 and earlier have no update check and send the device ID only on some requests.
- **Impact:** Stage 1 checks only where old apps already send the device ID; strict checks wait for new-format races and new-app games (Stage 3).

**FC-3:** Race code input of old apps
- **Description:** keeps digits only, first 6, submits only at length 6.
- **Impact:** the new format must contain fewer than 6 digits (FR-A01, FR-C04).

**FC-4:** The update check works only from the first build that has it
- **Description:** builds before prod2 have no update check (007).
- **Impact:** old builds are reached only through the race code format; the minimum-build rule applies from prod2 on.

**FC-5:** Store review delay
- **Description:** iOS review can lag behind Google Play.
- **Impact:** per-platform minimum / recommended values (FR-A12), raised manually (FR-A17).

### Feature-Specific Assumptions

**FA-1:** The production API key equals the app literal.
- Basis: the app sends only the literal and works in production. Validation: check Cloud Run env `X_API_KEY`.

**FA-2:** Cloud Run appends the real client IP to the forwarded-for header.
- Validation: log `req.ip` and the raw header for one admin request after FR-B06 and confirm the IP.

**FA-3:** Almost no unused legacy codes exist (a few gifted ones).
- Basis: product owner, 2026-11-05. Impact: legacy codes can stay valid indefinitely.

**FA-4:** Admin `ADMIN_SKIP_IP_CHECK` is not set in production.
- Validation: check Cloud Run env during Stage 1.

---

## 12. References

**Project Context:**
- Constitution: `city-alert-ai/.ai_project_memory/constitution.md`
- Backend constitution: `city-alert-ai/.ai_project_memory/constitution-backend.md`
- Frontend constitution: `city-alert-ai/.ai_project_memory/constitution-frontend.md`
- Architecture: `city-alert-ai/.ai_project_memory/architecture.md` (Security Architecture)

**Related Specifications:**
- `city-mission-hub/specs/004-android-r8-optimization` — R8, folded into prod2 (FR-A08, FR-A09)
- `city-mission-hub/specs/005-native-maps` — the prod2 release this ships with
- `city-mission-hub/specs/007-app-update/research.md` — incorporated (incident, how it works today, D-1 to D-8); FR-A07, FR-A11 to FR-A19
- Workspace `specs/003-force-signin-and-race-code` — race code button
- Workspace `specs/006-mission-leaderboard-scores` — leaderboard contract (FR-C07)
- Workspace `specs/007-montonio-card-payments`, `specs/008-payments-plan` — purchased codes (FR-C02, FR-C10)

**Code Evidence (verified 2026-11-05):**
- Backend: `src/server.js:27` (API key fallback), `:152-172` (routes behind API key), `:166` (workspace without API key)
- Backend: `src/services/raceService.ts:261` `getRaceByCode()`, `:486` `getRacePhotos()` (retention filter `:506`), `getRaceLeaderboard()` (`gameId: row.id`)
- Backend: `src/controllers/gameController.ts` `getPhotos()`, `endGameSession()`, `logTask()`, `logGameState()`
- Backend: `src/services/gameStatsService.ts:807` (leaderboard `gameId`), `:873` `stripEmail`, `:948` window, `:600` retention filter
- Backend: `src/controllers/authController.ts:45` `authAnonymous()`, `:309` `authMock()`, `:373` migration call; `src/services/authService.ts:276`
- Backend: `src/middleware/adminAuth.js` `getClientIP()`; `src/utils/raceCodeGenerator.ts:14`, `:42`, `:65`
- Backend: `docker/postgres-init/06-races.sql:10`, `19-paysera-orders.sql:38`, `20-montonio-orders.sql:46` (`VARCHAR(6)`)
- App (prod / prod2): `components/RaceCodeCard.tsx:71`, `:106`, `:189`, `:202`, `:248-249`; `services/raceApi.ts` (`fetchRacePhotos`, `getLeaderboard`, `getRaceInfo`); `services/gameStatsApi.ts` (`startGame` `appVersion: '1.0.0'`); `services/gameHistoryApi.ts` (device ID on history and photos); `constants/gameDefaults.ts` `API_CONFIG.apiKey`
- Workspace: `src/pages/GameDetail.tsx:397-401` (shows `appVersion`)
- App update (from 007, branch `reactmap` 2026-10-30): `app.config.js` `updates.checkAutomatically: 'ON_LOAD'`, `runtimeVersion.policy: 'nativeVersion'`; OTA check in `app/index.tsx` with `OTA_CHECK_TIMEOUT_MS` (`constants/gameDefaults.ts`); `services/dataSync.ts` fetches `url.json` (`${DEFAULT_BASE_URL}/url.json?_t=…`); store IDs in `app/challenge/end/[id].tsx`; unknown task type falls to `components/task/TaskContentRenderer.tsx` `default:`; `expo-application` installed
- Data: `city-alert-data/url.json` (no `appUpdate` block yet)

---

## Clarifications

### Round 1 (2026-11-05)
- Q: New race code format? → A: 5 digits + 2 letters (7 characters), no O/I/L, case-insensitive.
- Q: Include the spec 007 launch update check in prod2? → A: Yes, in prod2. Additionally the real app version must reach the backend on game start and be visible in city-alert-workspace.
- Q: R8 (spec 004) in this release despite 004 FR-007? → A: Yes, with two staging builds (with/without R8) for attribution.
- Q: Rate limiting dependency? → A: `express-rate-limit` approved.

### Round 2 (2026-11-05)
- Q: After Stage 3, what does an old app get when it creates a race? → A: A legacy 6-digit code; such races keep today's behaviour.
- Q: Rotate the API key in this release? → A: No.
- Q: App version in the workspace? → A: Only send the real value; game detail already shows it.

### Round 3 (2026-11-05) — spec 007 incorporated
- Q: Where does the app learn the minimum version (007 Q-5)? → A: Only `url.json`; no backend enforcement.
- Q: Build below minimum while a game is active or paused (007 D-5, Q-4)? → A: Let the player finish; show the screen when the game ends or on the next launch without a game.
- Q: How often to show the recommended screen (007 Q-1)? → A: On every launch.
- Q: What else goes into prod2? → A: Mission-level safety net (007 D-8). Android in-app updates (007 Q-3) not included.
- Q (raised by user): Who raises `minBuild`? → A: The product owner, manually, every time; no release checklist or automation needed.

### Round 4 (2026-11-05) — rate limiting and shared IPs
- Q (raised by user): Mobile carriers may put many players behind one IP — will rate limiting block them? → A: Yes, plain per-IP limits could. Count only failed requests (race code not found, failed admin login); no overall or photo-validation limit.
- Q: Race code lookup limit? → A: 20 failed lookups per minute per IP (user's choice; acceptable together with FR-B01).

### Round 5 (2026-12-08) — game owner check
- Q: Owner check for end / task / state / rate-prompt only on games started by prod2+ (FR-C08)? → A: Dropped: telling old and new games apart by recorded app version is confusing, and a wrong refusal silently loses results. Instead hide other players' real game IDs everywhere they are returned (FR-C07 extended to race leaderboard and race photos). Checked: no DB change and no app change needed.

### Earlier decisions in the same conversation (2026-11-05)
- Development and production use the same backend → mock sign-in restricted, not disabled.
- Old legacy codes stay valid; almost none unused (a few gifted).
- Backend is not changed for the new code format until prod2 has been live for a few days.
- From then on, races with purchased codes can be joined only with the new app; the purchase email explains how to update.
- Work proceeds iteratively from `backlog.md`.

---

## Execution Status

- [x] User description parsed
- [x] Key concepts extracted
- [x] Ambiguities marked and resolved (2 rounds)
- [x] User scenarios defined
- [x] Requirements generated
- [x] Entities identified
- [x] Review checklist passed
