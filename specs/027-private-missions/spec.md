# Private missions (opened by a code, not listed)

**Created**: 2026-12-10
**Status**: App done: committed in `fa30a19` (city-alert `prod2`, pushed), checked on a device (owner, 2026-12-11). `private` is set in `city-alert-data` for events, when needed. Left: `city-alert-tools` `generate_public_missions.py` still copies a private mission into the public web files (do not run it for a private mission until changed)
**Priority**: Low — for private events; no deadline
**Input**: "kaip in develop mission … private mission, jos nebūtų rodomos sąraše (pats load'as vyktų kaip ir kitų), tačiau misija būtų pasiekiama tik per įvestą kodą (tokios misijos privatiems renginiams ir panašiai)"

## 1. Goal

A mission that players cannot see in the mission list or on the map, but that is synced like every other mission and opens when the right code is entered. Used for private events. Old app builds neither show nor open it. Once a player has opened it with a code, it stays in their list until the app is restarted, so leaving the mission page does not lose it; opened from the list it looks the same as when the code was entered: the mission page shows the race code card and the start joins that race.

## 2. What exists today (checked in code, 2026-12-10)

**Opening a mission by a code already works: the race code.**
- The "Race" tab and the code card (`components/RaceCodeCard.tsx`, mode `enter`): `getRaceInfo(code)` (`services/raceApi.ts:203`, `GET /v1/race/:code`) → `cachedChallenges.find(c.code === raceInfo.challengeCode)` (`RaceCodeCard.tsx:169`) → `/challenge/<code>?raceCode=…&raceId=…`. The lookup does **not** use the listing rule, only the synced list.
- Race mode skips the paid-mission gate (`isLockedPremium` is false when `isRaceMode`, `app/challenge/[id].tsx`), which is how paid missions are played by code today.
- A race has `scheduledAt` (up to 7 days ahead in the app), a team cap (2–10 on a free mission, 2–5 / 2–3 on paid ones, `app/race/create/[challengeCode].tsx:46-51`), a leaderboard and an end (`docs/architecture.md` Races). Codes are 7 characters since prod2.

**Who can create a race.**
- In the app: from the mission screen (`canCreateRace`, `utils/missionStartRules.ts`: needs an active subscription, and a race plan for a paid mission) → `/race/create/<code>`. Both need the mission to be reachable from the list.
- Backend `raceController.create` (`city-alert-backend/src/controllers/raceController.ts:55-105`): request validation and the active-race limit only; the limit does not apply to admin (`is_test`) accounts. I found **no plan or mission check in the backend** (guess from reading the function; not tested).
- Races can also be bought on the website (voucher email with the code, `docs/architecture.md:59`); not touched here.

**Visibility rule (spec 025, built 2026-12-10).** `isMissionVisible` (sync, cache) and `isMissionListed(mission, build, isAdmin)` (list, map; `utils/missionVisibility.ts`). `inDevelop` hides a mission from non-admins using `active: false` + `activeFromBuild`. Sync keeps `isMissionVisible`, so the mission is downloaded.

**Other lookups of `cachedChallenges` without the listing rule** (a private mission found there is fine, they are not lists): `app/race/code/[raceCode].tsx:16`, `app/race/create/[challengeCode].tsx:31`, `app/challenge/[id].tsx:121`, `hooks/useHistoryMissionLookup.ts:13` (a finished private game still shows its title in the history), `components/RaceCodeCard.tsx:169`.

**Web and tools.** The web reads `active` strictly, so `active: false` hides a mission there (`city-alert-web/src/components/MissionsList.tsx:67`, `missionDetailRoute.tsx:24`). `city-alert-tools/missiontools/generate_public_missions.py:148` copies `active` into the public list; it does not skip any mission, so a private mission's title and text would land in the public file if the generator is run (not run, not read further).

**Privacy of the content.** Tasks, images and `missions.json` are public files in `city-alert-data`, and every new build downloads the mission. "Private" therefore means **not listed**, not secret.

## 3. Changes

### Data: `city-alert-data/v1/missions.json`

```json
"active": false,
"activeFromBuild": <first build with this feature>,
"private": true
```

- Old builds: `active: false`, so they hide it, do not sync it and cannot open it (a race code for it shows "invalid code (mission: …)", the existing `RaceCodeCard.tsx:176` message).
- New builds: synced; hidden from the list and map; opens through a race code.
- Finished: remove `private` (and set `active: true` if it should be public).
- `private` and `inDevelop` together: both hide it; admins still see it.

### App: `city-alert` (`prod2`)

1. `utils/missionVisibility.ts`: `isMissionListed` also returns false for `mission.private === true`, except for an admin or a mission the player has unlocked in this session (below). One rule for the list, the tap guard (`app/challenges/index.tsx:162,236`) and the map (`mapMissionsFor`). Sync is unchanged. `inDevelop` is not unlocked by a code (admins only).
2. **Unlocked in this session.** A small store `useUnlockedMissionsStore` (zustand, **not persisted**): mission code → `{ raceCode, raceId }`, and `unlock(code, raceCode, raceId)`. `RaceCodeCard` calls it when the code is valid and the mission is found, right before it navigates (`components/RaceCodeCard.tsx`, after the lookup at `:169`; the same `raceInfo.raceCode` / `raceInfo.id` that go into the URL there). The list and the map read the store, so the mission is listed (on the map too, if it is a geo mission in the app language) until the app process ends. A sync does not clear it. After a restart it is hidden again; the player's game stays in the history and the code can be entered again.
   **Opening it from the list or the map** goes through the one tap handler (`app/challenges/index.tsx:226-250`, builds `/challenge/<code>?tab=…`). For an unlocked mission it adds `raceCode` and `raceId`, i.e. the same URL the code card uses, so the mission page is in race mode: the race card with the code and the team count (as today, `app/challenge/[id].tsx` `isRaceMode`), and Start joins that race. A player therefore cannot start a private mission outside a race (an admin without an entry still can).
   If the race has meanwhile ended, is full, or the player already joined, Start shows the existing race messages (`race.raceEnded`, `raceFull`, `alreadyJoined` in `commitMissionStart`); nothing new is built for it. A mission that is still running for the player is resumed from the game state, not from this list.
3. Types: `private?: boolean` in `services/dataSync.ts` and the `MissionLike` of `utils/missionClusters.ts`; `'private'` in the key list of `scripts/format-data.js`.
4. The race screens and the history lookup do not change: they already find the mission in the synced list. The Race tab stays as it is.

### Tools

`city-alert-tools/missiontools/generate_public_missions.py`: skip missions with `private: true` (and `inDevelop: true`), so the website and the public file do not list them. Only the key check is added; the generator is not run here.

### Backend, workspace, manager

No change. The races of a private mission are created by an admin account in the app (they see the mission in the list).

## 4. Tests

**Unit** (offline, vitest): in `missionVisibility.test.ts`: a private mission is hidden from players, shown to an admin, shown to a player who unlocked its code, hidden on an old build number; `private: "true"` (string) does not count; unlocking does not show an `inDevelop` mission to a player. The unlocked store: `unlock` adds the code once; nothing clears it but a restart (it is not persisted). `RaceCodeCard`: a valid code unlocks the mission (with race code and id) before navigating; an invalid code, a full or ended race unlocks nothing. The tap handler: an unlocked mission opens with `raceCode` and `raceId`, a normal mission without. In `missionClusters.test.ts`: `mapMissionsFor` drops it for a non-admin. In `bundledMissions.test`: `private` is a boolean; `private: true` needs `active: false` and a positive integer `activeFromBuild` (same rule as `inDevelop`). The generator: a small Python check if the tools repo has a test setup (not looked at).

**Device check** (new build, a private mission in the data, a race created for it by an admin):
- Player: the mission is not in the list or on the map; the Race tab accepts the code and opens the mission start screen in race mode; leave the page and open the list: the mission is there (and on the map); tap it: the page shows the same race code card as after entering the code, and Start joins the race; the team plays and the race leaderboard works; after the game the history shows the mission title. Restart the app: it is hidden again.
- Old build: the code gives "invalid code".
- A wrong or expired code gives the usual race errors.

## 5. Decisions

- 2026-12-10: same data pattern as `inDevelop` (`active: false` + `activeFromBuild` + a flag): old builds cannot show or open it, sync stays unchanged (owner: "kaip inDevelop").
- 2026-12-10: the code is a **race code**, everything as today; players see the mission only after entering it (owner). No backend or schema change.
- 2026-12-10: admins see private missions in the list (owner).
- 2026-12-10: races for private missions are created by an admin in the app, nothing else changes (owner).
- 2026-12-10: the code is entered in the existing Race tab (owner).
- 2026-12-10: after a code opened the mission, it stays listed until the app restarts (owner's wish: "bent jau iki apso persikrovimo"); kept in memory only.
- 2026-12-10: opened from the list, the mission page shows the entered code, as after entering it (owner); it is a race-mode entry, so a private mission is not started outside a race.
- 2026-12-10: unlocked missions are not saved on the phone (owner).
- 2026-12-10 (assumption): the visibility rule stays in one helper (`isMissionListed`), so list, tap guard and map cannot disagree.

## 6. Considered and not pursued

- A reusable mission access code stored in `missions.json`: the file is public, so the code would be readable by anyone.
- A reusable access code checked by the backend (a new table or a column, plus an endpoint): works for solo play and unlimited players, but is a schema and API change. Only if a race ever stops fitting (solo play, more than 10 teams); needs the owner's approval first.
- Not syncing the private mission until a code is entered: needs a download step in the middle of the code flow and a backend answer that carries the mission; much bigger, and the content is public anyway.

## 7. Open questions

None. Decided 2026-12-10: the unlocked missions are not remembered across restarts (owner).

## 8. Built

2026-12-10, `city-alert` `prod2`, uncommitted:
- `utils/missionVisibility.ts`: `isMissionListed(mission, build, isAdmin, unlocked?)` (private: admins, or unlocked; in-development: admins only). `utils/missionClusters.ts`: `mapMissionsFor(..., isAdmin, unlocked)`.
- `store/useUnlockedMissionsStore.ts` (mission code → `{ raceCode, raceId }`, memory only). `components/RaceCodeCard.tsx` unlocks right before it navigates. `utils/missionOpenPath.ts` + `app/challenges/index.tsx`: the tap handler, the list and the map use the store; an unlocked mission opens with `raceCode` and `raceId` (race mode, shows the code).
- Types (`services/dataSync.ts`), `scripts/format-data.js` key `private`.
- Tests: `missionVisibility` (8 new), `missionClusters` (2), `useUnlockedMissionsStore`, `missionOpenPath`, `raceCodeEntry` (unlock after a valid code; nothing for an unknown code, ended race, race that cannot be joined, already joined, mission this phone lacks), `bundledMissions` (`private` needs `active: false` + `activeFromBuild`).
- Checks: `npx vitest run` offline with the network block, 198 files passed (`hrefLinksValidation`, which fetches external links, left out); `tsc` 107 errors = HEAD; eslint 0 errors on the touched files.
- **Not done:** `city-alert-tools/missiontools/generate_public_missions.py` skipping `private` / `inDevelop` missions (§3 Tools). The checkout on this machine has an older generator than its own test: `test_generate_public_missions.py` imports `is_public_active` and `merge_mission_lists`, which the file does not define (and `get_mission_language` takes a code, the test passes a mission). Add the skip when the current generator is in hand; until then do not run the generator with a private mission in `missions.json`.
- 2026-12-10 fix (found while reviewing, now in commit `8af9eb3`): the unlock applied to every mission, so a raced public mission later opened from the list in race mode with the old code ("already joined"). Now `RaceCodeCard` unlocks only `private: true` missions and the list uses `unlockedRaceFor` (`utils/missionOpenPath.ts`); tests in `raceCodeEntry` and `missionOpenPath`.
- Left: set `private` / `activeFromBuild` on a mission in `city-alert-data`; create the race for it with an admin account; device check (§4).

2026-12-11: app committed in `fa30a19` and pushed; checked on a device (owner). Data: used for events, on demand (the `test-geo` `private: true` edit in `city-alert-data` is local, uncommitted). Not done: the generator change in `city-alert-tools/missiontools/generate_public_missions.py` (no `private` handling yet, checked 2026-12-11).
