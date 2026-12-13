# Missions: from a new mission to the app bundle

How a mission's content moves between the repos. Hash sync: spec [028](../specs/028-mission-content-hash-sync/spec.md). Skills: `/new-mission` (start a mission), `/bundle-missions` (ship it inside the app before a build).

## Where a mission lives

| What | Where |
|------|-------|
| Mission list entry (title, location, circle, `active`, …) | `city-alert-data/v1/missions.json`; the app bundle's copy is `city-alert/config/missions.json` |
| Tasks | `city-alert-data/v1/tasks/<code>.json` (+ `<code>_extended.json` for task types old builds must not get); bundle copy `city-alert/config/missions/` |
| Images, audio | `city-alert-data/v1/img/<folder>/…`, `v1/audio/<folder>/…`, start gallery `v1/preview/<code>/`; never bundled (app size). `<folder>` is the entry's `folder` (wizard/fairy missions share `wizard`), else the code |
| List cover | `city-alert-data/v1/img/<cover>.webp`; bundled in `city-alert/assets/images/covers/` by `npm run covers:sync` (spec 006) |
| Hashes | `city-alert-data/v1/url.json` `remoteMissionHashes` per task file and `missionListHash` for `v1/missions.json` (both written by `node scripts/mission-hashes.js`, which also copies `v1/url.json` to the root `url.json` for old builds and the GitHub fallback; edit only `v1/url.json`, spec 029); bundle: `city-alert/constants/bundledMissionHashes.ts` (generated, incl. `BUNDLED_MISSION_LIST_HASH`) |
| Old builds (before 028) | `url.json` `remoteMissions` (which missions to download) and `remoteMissionVersions`; kept by the script, see below |

## How the app picks the content (builds with spec 028)

- A mission is **remote** when `url.json` has its hash. Without a hash the bundled tasks are used.
- Per file (tasks, extended, and `missions.json` itself): the bundled copy if its hash matches `url.json`, else the stored download if it matches, else download (verified by hash). Offline: stored or bundled copy, no request.
- Commit `v1/url.json` and `url.json` together with the `v1/tasks` / `v1/missions.json` changes it was computed from: the hook checks the working tree, not what is staged. A hash that does not match the pushed file makes phones download that file on every launch until it is fixed.
- Dev build: `DEV_MISSION_SOURCE: 'config'` (default) takes everything from `city-alert/config/`; `'remote'` + `DEV_DATA_URL_OVERRIDE` reads a local `city-alert-data` server (`python3 -m http.server 8080` in the repo, the computer's LAN address). Both in `city-alert/constants/gameDefaults.ts`.

## 1. A new mission, remote first

In `city-alert-data`:

1. Task file `v1/tasks/<code>.json` (and `_extended.json` only when it uses task types released builds do not know; they drop unknown types anyway since build 121).
2. Entry in `v1/missions.json`. While it is not ready: `"active": false`, `"activeFromBuild": <first build with spec 025>`, `"inDevelop": true` (admins only) or `"private": true` (opened by a race code). Never `active: true` together with `inDevelop: true`.
3. Media under `v1/img/<folder>/`, cover in `v1/img/`.
4. `npm run format`, `npm run validate`, `node scripts/mission-hashes.js`. The script also adds the new mission to `remoteMissions`, so old builds download it once it is active. The pre-commit hook refuses a stale `v1/url.json` or a root `url.json` that differs from it.
5. Push to `stage` (live content). New builds see the change at their next launch.

Released: `"active": true`, remove `inDevelop` / `private` / `activeFromBuild`.

Outside the data repo, when the mission is public or paid:

- **Web** (`city-alert-web`): per-mission map file `python city-alert-tools/missiontools/generate_public_mission.py --mission <code>` → `public/missions/<code>.json`; list and texts in `src/config/missionsContent.ts`, bundles in `src/config/missionBundles.ts`, a landing page and `src/config/<code>Content.ts` for wizard missions (see `birzu_burtininkas`, `klaipedos_burtininkas`). Do not run the generator for a private mission (its text would become public).
- **Paid**: `city-alert-backend/src/config/ticketMissions.ts` (price, start, duration) and `city-alert-web/src/config/pricing.ts`. A backend change deploys with a push to `prod`.
- **Workspace** route map: copy the task files into `city-alert-workspace/public/missions/` and the entry into `public/missions.json` (manual).

## 2. Changing a mission's content

Edit in `city-alert-data` (tasks or the mission list), run `npm run format` and `node scripts/mission-hashes.js`, push. Phones download only the changed file. For old builds the script sets the mission's `remoteMissionVersions` tag to `"2.0.0"`, so they download it too.

## 3. Bundling missions into a new app build

In `city-alert` (`prod2`):

```bash
npm run bundle-missions -- <code> [<code> …]
```

- Copies `v1/tasks/<code>.json` (+ extended; a local extended without a published one is removed) from `../city-alert-data` and the mission's entry into `config/missions.json`.
- Regenerates `services/bundledMissionData.ts` (static imports: every task file in `config/missions` ships with the app) and `constants/bundledMissionHashes.ts`.
- Without codes it only regenerates. `node scripts/bundle-missions.js --check` and `__tests__/data/bundledMissionHashes.test.ts` fail while a generated file is stale.

Then `npm run covers:sync` (list covers into `assets/images/covers/`, spec 006: bundled covers are never downloaded; a new mission's cover is downloaded until it is bundled) and `npx vitest run`. Once the build is out, phones with it download nothing for these missions until the content changes again.

To stop bundling a mission: delete its files from `config/missions/` and its entry from `config/missions.json`, then `npm run bundle-missions`.

## Local testing without a push

- Mission content: edit `city-alert/config/missions/<code>.json` (and `config/missions.json`), reload the dev build. Run `npm run bundle-missions` before committing the app.
- New images or audio: they come from the media host, so either push them to `city-alert-data` or use `DEV_DATA_URL_OVERRIDE` with a local server.

## Old builds

They read only `remoteMissions` and `remoteMissionVersions` and ignore `remoteMissionHashes`. `scripts/mission-hashes.js` keeps both right (new mission → `remoteMissions`, changed mission → tag `"2.0.0"`). Both keys leave `url.json` once most players have updated (`appUpdate.minBuild`).
