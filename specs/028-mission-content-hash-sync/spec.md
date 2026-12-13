# Mission content sync by hash

**Created**: 2026-12-11
**Status**: Pushed 2026-12-13 (stages 1–3 + manager): city-alert-data `stage` 438b4c2 (2026-12-12), city-alert `prod2` d8f19a3 (1.0.67 / 167), city-alert-manager `main` e10b4e5. Dev-build checks on Android done (§8); release-build device check pending (§4)
**Priority**: Medium: every launch re-downloads up to 38 task files that have not changed; manual version tags are easy to get wrong
**Input**: "dabar remote sync'as vyksta leidžiantis app'ui arba užbaigus misiją, visi remote failai, jei neatitinka url, yra persiunčiami iš naujo … gal būtų prasminga turėti kažkokį hash'ą … jei ne, tiesiog išsisaugoti cache ir naudoti jį … man dabar šiek tiek annoying kiekvieną kartą tikrinti, pasikeitė versija ar ne … labai svarbu, kad dev metu galėčiau imti misiją iš config … kaip aš dirbsiu lokaliai (be push'o)"

## 1. Goal

The app should download a mission's tasks only when they actually changed, and use its stored copy otherwise. Today it re-downloads every remote mission whose version tag differs from the bundled one, even when the stored copy is already that version. The owner should not maintain version tags by hand: a script computes a hash per mission, and the app compares hashes. In dev, missions come straight from `config/missions`, so a mission can be changed and tested locally without pushing anything.

## 2. What exists today (checked in code, 2026-12-11)

**When sync runs**
- `performSync` once per session at launch, after the OTA check, skipped while a game is ACTIVE or PAUSED (`city-alert/app/index.tsx:257-275`).
- Again when the mission list is empty and the sync copy is missing (`city-alert/app/challenges/index.tsx:137-150`). This is the "after the mission ends" case: a launch during a game skips sync, so the list can be empty once the game ends. No other caller (`grep performSync`).

**What sync downloads** (`city-alert/services/dataSync.ts:473`)
1. `url.json` from `DEFAULT_BASE_URL` (raw GitHub, branch `stage`, `constants/gameDefaults.ts:3`), `?_t=` + `no-cache` (`dataSync.ts:109-124`).
2. `v1/missions.json` from `baseUrl` (`https://city-alert-data.pages.dev`), cache-busted, when `remoteMissionList` is true (`dataSync.ts:314-344`). In `__DEV__` the bundled `config/missions.json` is used instead (`DEV_USE_BUNDLED_MISSION_LIST`, `gameDefaults.ts:6`, `dataSync.ts:231-236`).
3. Tasks of every visible mission, 4 at a time, inside a 10 s budget (`SYNC_MISSION_CONCURRENCY`, `SYNC_TOTAL_BUDGET_MS`, `gameDefaults.ts:48,55`), `loadMission` per mission (`dataSync.ts:510-565`).
4. Mission list images with the time left.
- The result (merged tasks of all missions) is saved to AsyncStorage `cached_tasks` (`CACHE_KEYS.TASKS`, `dataSync.ts:16-20,448-466`).

**`loadMission`** (`city-alert/services/missionLoader.ts`)
- Remote only when the code is in `url.json` `remoteMissions` (19 missions today, `city-alert-data/url.json`).
- Skips the fetch only when `remoteMissionVersions[code] === BUNDLED_MISSION_VERSIONS[code] ?? BUNDLED_MISSIONS_VERSION` (the app version, `constants/bundledVersions.ts`). Otherwise it fetches `v1/tasks/<code>.json` and `<code>_extended.json` (2 requests, `?t=Date.now()` + `no-cache`, `services/missionCache.ts`). So with tags that differ from the bundle, all 19 missions are re-downloaded on every launch: up to 38 requests.
- The raw main file is stored in `content/v1/data/missions/<code>.json` (`missionCache.ts`). Neither a version nor the extended file is stored next to it.
- **Bug:** when the sync budget is spent (`skipRemote`), it returns `finalizeTasks(cached, [])`: the stored main file without the extended tasks. Sync then overwrites that mission in `cached_tasks` with it, so the extended tasks are missing until the next full sync. Affects the 14 remote missions with an `_extended.json`. Found by reading the code, no test.
- `finalizeTasks` merges main + extended and drops task types this build does not know (`KNOWN_TASK_TYPES`, `utils/matchmaker`). So `cached_tasks` is build-specific: after an app update a stored merged copy may lack task types the new build knows.
- Bundled tasks: static imports of `config/missions/*.json` (`missionLoader.ts:1-46`, maps `BUNDLED_MISSIONS` / `BUNDLED_EXTENDED`). The 41 files that also exist in `city-alert-data/v1/tasks/` are byte-identical today (checked with `cmp`). `london*`, `bernardinai_wizard_pl/ru` exist only in the app; `prague_wizard_en(_extended)` is in both folders but not in `BUNDLED_MISSIONS` or `remoteMissions`.

**Mission screen**
- Takes the tasks from `cachedTasks[code] || []` (`app/challenge/[id].tsx:148`). It does not load a missing mission. Not checked: what the screen shows with no tasks.

**Media** (images, audio, `services/contentCache.ts`)
- Downloaded only when the file is missing (`ensureContentCached`, `:186`). Never refreshed: a replaced image with the same name never reaches a phone that has it. `IMAGE_CACHE.imageBusting` is false (`gameDefaults.ts:442`).

**Other**
- `expo-crypto` is already a dependency (`city-alert/package.json:53`), not used yet.
- `city-alert-data/pre-commit` validates JSON only.
- Old builds read `remoteMissions` and `remoteMissionVersions`; they must keep working.

## 3. Changes

### Hash

- Per file: SHA-256 of the file text, UTF-8, BOM stripped, lower-case hex, first 16 characters. Main and extended are hashed separately, so a change to one file downloads only that file.
- In `url.json`, a new key (old builds ignore it):

```json
"remoteMissionHashes": {
  "ona": { "tasks": "3f2a…", "extended": "9b1c…" },
  "tuskulenai": { "tasks": "77d0…" }
}
```

- A mission is remote for new builds when it has an entry here. `remoteMissions` and `remoteMissionVersions` stay in `url.json` for old builds only; new builds do not read them.

### `city-alert-data`

1. `scripts/mission-hashes.js`: hashes every `v1/tasks/<code>.json` and its `<code>_extended.json` (when present) and writes `remoteMissionHashes` into `url.json`. Other keys are kept; the file is rewritten with 4-space JSON. `--check` exits non-zero when `url.json` is stale.
   - **Old builds:** when a mission's hash changes (compared with the `url.json` being replaced) and it has a `remoteMissionVersions` entry, the script sets that entry to `"2.0.0"`. No build has that version, so old builds always download that mission. Unchanged missions keep their tag, so old builds keep using their bundle for them. New builds do not read `remoteMissionVersions`.
   - A **new** mission (no previous hash, while `url.json` already had hashes) is added to `remoteMissions`, so old builds download it instead of finding no tasks (stage 2, 2026-12-11). The list is not generated from all files: that would add 7 missions to old builds' remote list (`future`, `prague_wizard_en`, `soviets`, `soviets2`, `test-geo`, `test-virtual`, `worlde`).
2. `pre-commit`: runs `node scripts/mission-hashes.js --check` and refuses the commit when stale. The message says which command to run.
3. `__tests__`: hash of a sample file, BOM handling, stale detection.

### `city-alert`

1. **Bundled missions.** `scripts/bundle-missions.js` (`npm run bundle-missions [-- <code>…]`, stage 2): copies missions from `city-alert-data` when codes are given, then generates `services/bundledMissionData.ts` (static imports of every file in `config/missions`) and `constants/bundledMissionHashes.ts` (same hash) `{ [code]: { tasks, extended? } }`. Generated, not edited by hand.
2. **Stale check.** `__tests__/data/bundledMissionHashes.test.ts` recomputes the hashes with node `crypto` and compares them with the generated file. If `config/missions` changed and the script was not run, vitest fails.
3. **Stored copies.** `services/missionCache.ts` stores both raw files, `<code>.json` and `<code>_extended.json`, plus `<code>.hashes.json` with the hashes of what is stored. The raw files are kept, not the merged result, because `finalizeTasks` depends on the build (§2).
4. **`loadMission`** (`services/missionLoader.ts`), per file (tasks, extended), with `want` = the hash from `url.json`:
   - no entry in `remoteMissionHashes` → bundled (as today for non-remote missions);
   - `want` = bundled hash → bundled file, no request;
   - `want` = stored hash → stored file, no request;
   - otherwise fetch `v1/tasks/<file>?h=<want>` (the hash replaces `?t=`, so the CDN may cache it). Hash the response with `expo-crypto`. Equal → store file + hash. Different (the CDN still serves the old file right after a publish) → use the content for this launch, do not store the hash, so the next launch asks again;
   - fetch failed → stored file, else bundled.
   - Then `finalizeTasks(main, extended)` as today.
   - `url.json` not loaded (offline) → stored files when present, else bundled; no requests.
5. **`skipRemote`** (sync budget spent): stored main + stored extended, else bundled main + extended. Never main without its extended. This fixes the bug in §2.
6. **Remove** the `BUNDLED_MISSION_VERSIONS` / `remoteMissionVersions` comparison and `constants/bundledVersions.ts` once nothing reads it. Keep the `remoteMissionVersions` parsing only if a test or log needs it; otherwise drop it.
7. **Dev source.** In `constants/gameDefaults.ts`, next to `DEV_API_URL_OVERRIDE`:
   - `DEV_MISSION_SOURCE: 'config' | 'remote'`, default `'config'` in `__DEV__`. With `'config'`, `loadMission` returns the bundled tasks of `config/missions` directly: no request, no stored copy, no hash. Release builds ignore it.
   - `DEV_DATA_URL_OVERRIDE: string`, empty by default. When set (e.g. `http://192.168.x.x:8080`), `url.json`, `missions.json`, tasks and media are read from there instead of GitHub / Pages. This is used with `'remote'` and a local server of `city-alert-data` (e.g. `python3 -m http.server 8080` in the repo).
8. **Mission opened without tasks.** `app/challenge/[id].tsx`: when `cachedTasks[code]` is empty and the game is not active, call `loadMission(code)`, put the result into the store, and show a loading state until then. If it fails offline, show "no internet" with a retry button. Only a remote-only mission whose first sync failed can reach this, because a bundled mission always has tasks.

### Stage 3: `missions.json` by hash (2026-12-11, owner)

`v1/missions.json` (80 KB for 32 missions, about 2.5 KB per mission) is downloaded on every launch today (`fetchChallenges`, `services/dataSync.ts`), and it grows with every mission.

- `city-alert-data`: `scripts/mission-hashes.js` also writes `missionListHash` (same hash of `v1/missions.json`) into `url.json`; `--check` and pre-commit cover it.
- `city-alert`: `npm run bundle-missions` also writes `BUNDLED_MISSION_LIST_HASH` (hash of `config/missions.json`) into `constants/bundledMissionHashes.ts`.
- App, remote list mode (`remoteMissionList: true`, not dev `'config'`):
  - url.json loaded with `missionListHash`: bundled list if its hash matches; else the stored list (AsyncStorage `remote_mission_list`, raw list + hash) if it matches; else download `v1/missions.json?h=<hash>`, verify, store. Download failed → stored, else bundled.
  - url.json loaded without `missionListHash` (data not updated yet): download as today, and store it (no hash) as the offline fallback.
  - url.json not loaded (offline): stored list, else bundled; no request (today it waits for the 3 s timeout first).
- The stored copy is the raw list; the build's visibility filter (`isMissionVisible`) still runs on it, as today.
- Old builds ignore `missionListHash`.



- Change a mission: edit `city-alert/config/missions/<code>.json` (and `config/missions.json` for list keys), reload the dev build. Nothing else is needed.
- Before committing the app: `npm run bundle-missions` (vitest reminds you).
- Publish content: change `city-alert-data/v1/tasks/…`, commit (pre-commit asks for `node scripts/mission-hashes.js` if needed), push to `stage`. Phones download only the changed files.
- Old builds need nothing from you: the script sets a changed mission's old tag to `"2.0.0"`.
- Test the remote path without a push: set `DEV_MISSION_SOURCE: 'remote'` and `DEV_DATA_URL_OVERRIDE` to the computer's local server.
- Release: `npm run bundle-missions -- <code>…` (or `/bundle-missions`) copies the content into `config/` and regenerates. New installs then download nothing until the content changes.

### Later stage (not in this spec's first build)

- **Media by hash:** the same idea for images and audio, so a replaced file reaches phones. Needs a media manifest; larger.
- **Memory:** keep only the playing mission's tasks in the store and read the others from disk (spec 017 metrics first).
- **`missions.json` by hash:** small file, low gain.

## 4. Tests

**`city-alert-data`** (node): the hash of a known file; BOM stripped; `--check` fails on a changed task file and passes after the script runs; a changed mission's `remoteMissionVersions` tag becomes `"2.0.0"`, an unchanged one keeps its tag, `remoteMissions` is untouched.

**`city-alert`** (vitest, offline, network block):
- `bundledMissionHashes.test`: the generated file matches `config/missions`.
- `loadMission` with mocked fetch / file system:
  - bundled hash matches → no fetch;
  - stored hash matches → no fetch, stored content;
  - changed tasks only → one fetch (tasks), extended from storage;
  - response hash differs → content used, hash not stored, fetched again next time;
  - fetch fails → stored, else bundled;
  - no entry in `remoteMissionHashes` → bundled;
  - `url.json` not loaded → stored / bundled, no fetch;
  - `skipRemote` → stored main + extended (regression for §2);
  - `DEV_MISSION_SOURCE 'config'` → bundled, no fetch.
- Sync integration: two launches with the same `url.json` → second launch makes no task requests (count the mocked fetches).
- Mission screen: empty tasks → loads the mission, offline → retry.

**Device check**:
- A clean install with network: the first launch downloads only the missions whose hash differs from the bundle; a second launch makes no task requests (⚡ Timings: `tasks` part near 0).
- Change one mission in `stage`: the next launch downloads only that file.
- Airplane mode on the first launch: missions play from the bundle.
- Old store build: still loads missions as before.

## 5. Decisions

- 2026-12-11 (owner): hash per mission instead of manual version tags; the bundled content stays and is compared by hash too; a stored copy is reused when its hash matches.
- 2026-12-11 (owner): in dev, missions come from `config/missions` by default; the remote path can be tested with a local server.
- 2026-12-11 (owner): all missions keep syncing at launch (smooth play afterwards); loading on opening a mission is only a fallback.
- 2026-12-11 (assumption): the hashes go into `url.json` (the app reads it first anyway, no extra request). The script rewrites `url.json` with 4-space JSON; its hand formatting changes once.
- 2026-12-11 (assumption): separate hashes for tasks and extended, 16 hex characters of SHA-256.
- 2026-12-11 (assumption): the downloaded content is verified with `expo-crypto` (already a dependency). `url.json` comes from raw GitHub and tasks from Pages, which deploy at different speeds; without the check, a stored copy could carry a hash it does not match and never update.
- 2026-12-11 (assumption): raw files are stored, not the merged tasks, because `finalizeTasks` depends on the build.
- 2026-12-11 (owner): `prague_wizard_en` stays as it is (`active: false` in both mission lists, so sync never loads it although the script hashes it). When finished, it goes to remote with its latest content.
- 2026-12-11 (owner): images and audio are never bundled (app size). In dev they come from the media host after a push, or from a local `city-alert-data` server via `DEV_DATA_URL_OVERRIDE` (nothing is added to the app).
- 2026-12-11 (owner): old builds: a changed mission's `remoteMissionVersions` tag becomes `"2.0.0"` (set by the script), so old builds always download it; `remoteMissions` stays manual. Both keys leave `url.json` once most players have updated.
- 2026-12-11 (checked): unknown task types are dropped by every build that may run (`finalizeTasks` + `KNOWN_TASK_TYPES` since build 121, commit `0c8ab72`; `appUpdate.minBuild` is 140), so a new task type in remote content does not break old builds: they play without that task.

## 6. Considered and not pursued

- **Load a mission's tasks only when it is opened:** fewer requests at launch, but the first open needs a network connection, often at the start point outside. The mission screen's route map needs the tasks. Kept only as a fallback.
- **Drop the bundled tasks:** every new install would download all remote missions (about 800 KB). Owner prefers bundling when the content matches.
- **Hashes in a separate file (`v1/tasks/hashes.json`):** keeps `url.json` hand-formatted, but costs one more request per launch.
- **Keep the version tags and also compare them with the stored copy:** fixes the re-download, but the tags stay manual.

## 7. Open questions

None.

## 8. Built

**Pushed 2026-12-13:** city-alert `prod2` d8f19a3 "sync missions from hashes" (with spec 029 and the dev reset fix), city-alert-manager `main` e10b4e5, city-alert-data `stage` 438b4c2 (2026-12-12). The "uncommitted" notes below are history.

**2026-12-11, uncommitted.**

`city-alert-data`:
- `scripts/lib/mission-hashes.js` (hash, `computeMissionHashes`, `updateUrlConfig` with the `"2.0.0"` rule, `isUpToDate`), `scripts/mission-hashes.js` (CLI, `--check`).
- `url.json`: `remoteMissionHashes` for 26 missions added; the file is now 4-space JSON. Other keys unchanged (checked against HEAD).
- `pre-commit`: runs `node scripts/mission-hashes.js --check`.
- `__tests__/missionHashes.test.ts`.

`city-alert`:
- `utils/contentHash.ts` (expo-crypto), `scripts/bundle-missions.js` + `npm run bundle-missions` → `services/bundledMissionData.ts` + `constants/bundledMissionHashes.ts` (32 bundled missions; all 26 remote hashes equal the bundled ones today).
- `services/missionCache.ts` rewritten: raw files + `<code>.hashes.json`, `fetchMissionFile` checks the hash.
- `services/missionLoader.ts`: `loadMission` by hash (`resolveMissionFile`); `skipRemote` keeps the extended tasks.
- `constants/gameDefaults.ts`: `getMissionSource` (`DEV_MISSION_SOURCE`), `getDevDataUrlOverride` (`DEV_DATA_URL_OVERRIDE`), `RemoteMissionHashes` state; `remoteMissions` / `remoteMissionVersions` state removed. `DEV_USE_BUNDLED_MISSION_LIST` follows the source.
- `services/dataSync.ts`: reads `remoteMissionHashes` and saves them (`remote_mission_hashes`); without url.json the saved copy is used with no downloads; the dev data URL replaces GitHub / Pages.
- `constants/bundledVersions.ts` deleted.
- `hooks/useMissionTasksFallback.ts` + `app/challenge/[id].tsx`: loading / offline + retry screen; new keys `common.loadingMission`, `common.retry` (lt, en, pl, ru).
- `vitest.setup.ts`: expo-crypto mocked with node crypto.
- Tests: new `__tests__/data/bundledMissionHashes.test.ts`, `__tests__/unit/utils/contentHash.test.ts`, `__tests__/unit/services/loadMissionHashes.test.ts`, `__tests__/integration/missionHashSync.test.ts`, `__tests__/unit/hooks/useMissionTasksFallback.test.tsx`; `bundledKlaipeda` and `bundledPlRuMissions` moved to hashes; `bundledVersionSync.test.ts` and `loadMissionSkipRemote.test.ts` deleted (replaced).

Differs from §3: the download keeps the `no-cache` request header next to `?h=<hash>`, so a CDN copy cached right before a publish is not reused.

Checks (offline, network block):
- city-alert-data: 7 files / 1162 tests passed (run with city-alert's vitest binary, the repo has no vitest installed; `hrefLinksValidation` left out); `pre-commit` exit 0.
- city-alert: vitest 203 files / 4443 passed (fewer than before: the per-mission version tests were removed); tsc 106 (baseline); eslint 0 errors, only warnings that were there before.

**2026-12-12:** city-alert-data pushed (`stage` 438b4c2): live `url.json` has `remoteMissionHashes` (26) and `missionListHash` `0cda978d02d2763e`; `mission-hashes.js --check` passes on the pushed tree.

**2026-12-13, dev reset:** `STORAGE_UTILS.clearStorage` (`utils/storageUtils.ts` `clearAllAppStorage`) kept the stored mission files, `remote_mission_hashes`, `remote_mission_list` (and `cached_*`, audio), so a dev "new user" launch still used yesterday's stored copy. Now it also calls `clearCache` (+ the two 028 keys), `clearStoredMissionFiles` (new, `services/missionCache.ts`) and `clearAudioCache`. Test `__tests__/unit/utils/storageUtils.test.ts`.
Dev check (Android, `DEV_MISSION_SOURCE: 'remote'`, url.json from Pages, bundled hash of `bernardinai_wizard_en` changed by hand): list `bundled copy matches url.json` (no download); only `bernardinai_wizard_en.json` downloaded and verified (170 ms), the other 26 from the bundle. Before the reset fix the stored copy matched and nothing was downloaded, as designed.
Same session, second sync after a game ended: `bernardinai_wizard_en` from the stored copy (19 ms, no download); whole sync 281 ms, `url.json (Pages)` 149 ms (the ~1.2 s on the first sync is Metro bundling the dynamic imports, dev only).

Left:
- Device check (§4).
- city-alert `prod2`: commit and push (city-alert-data is live, so the order is satisfied).
- `city-alert-manager` `src/lib/missionVersions.ts` still reads the deleted `bundledVersions.ts` (it does not crash: missing file → app version for every mission, so its bundled/remote comparison is wrong). To move to hashes.
  Plan (owner 2026-12-13, "paliekame ir kaip yra seniems naudotojams"): manager compares hashes like the app (bundled = `city-alert/constants/bundledMissionHashes.ts`, remote = `v1/url.json` `remoteMissionHashes`; same = tasks and extended equal; content diff shown when they differ). Next to it, per mission, what builds before 028 do: in `remoteMissions`? `remoteMissionVersions` tag vs the tag of the last build with `bundledVersions.ts` (1.0.66 / 166, its map kept frozen in the manager) → that build uses bundled or downloads. Older builds may carry older tags; not knowable per build.
  Built 2026-12-13, pushed e10b4e5: `src/lib/missionVersions.ts` (hashes from `bundledMissionHashes.ts` and `v1/url.json`; `legacy` per mission), new `src/lib/legacyBundledVersions.ts` (frozen tags of build 166), `src/lib/missionCompare.ts` (content diff when hashes differ), `src/components/VersionsViewer.tsx` (statuses: sutampa / telefonas atsisiunčia remote / tik bundled / tik remote; line "Seni buildai (iki 028)"), `src/app/page.tsx` (active source needs a url.json hash). Checked: tsc 0 errors (manager eslint config broken); run against the real repos: 26 sutampa, 6 tik bundled, old build 166 uses bundled for all.
- `city-mission-hub/docs/environments.md` updated for the new key.

**Stage 2 (2026-12-11, owner: "daryk iš karto viską"), uncommitted:**
- `city-alert-data` `scripts/lib/mission-hashes.js`: a new mission is added to `remoteMissions` (tests in `__tests__/missionHashes.test.ts`, 11 passed).
- `city-alert`: `scripts/mission-hashes.js` replaced by `scripts/bundle-missions.js` (copy from `city-alert-data` + generate); `services/bundledMissionData.ts` generated, the manual import list in `services/missionLoader.ts` removed (re-exports `BUNDLED_MISSIONS` / `BUNDLED_EXTENDED`). Rule: every file in `config/missions` is bundled, so `prague_wizard_en` (+ extended, inactive) is now bundled too; delete its files to drop it. `__tests__/data/bundledMissionHashes.test.ts` checks both generated files, that every file is bundled, and the list-entry insert. Copying `birzu_burtininkas` and `klaipedos_burtininkas` from `city-alert-data` changed nothing (identical).
- Docs: `city-mission-hub/docs/missions.md` (whole mission path) + index; skills `/new-mission` and `/bundle-missions` (`.claude/skills/`), listed in the hub README.

**Stage 3, `missions.json` by hash (2026-12-11), uncommitted:**
- `city-alert-data`: `computeMissionListHash`, `url.json` `missionListHash` (`a99128c6a5aed060`, computed from the working copy, which includes the uncommitted `test-geo` edit in `v1/missions.json`: commit them together); tests 1166 passed.
- `city-alert`: `BUNDLED_MISSION_LIST_HASH` in the generated hashes file; `services/dataSync.ts` `loadRemoteMissionList` (bundled / stored `remote_mission_list` / download, verified); `constants/gameDefaults.ts` `RemoteMissionListHash`. Also: offline (url.json not loaded) the stored list is used instead of the bundled one, with no request (before: bundled, because `remoteMissionList` stayed unknown).
- Tests: `__tests__/integration/missionHashSync.test.ts` +4 (second launch no list request, bundled match, offline stored/bundled, no hash = every time). vitest 203 files / 4452 passed, tsc 106, eslint 0 errors.
- Note: the pre-commit hook checks the working tree, not the staged files.

