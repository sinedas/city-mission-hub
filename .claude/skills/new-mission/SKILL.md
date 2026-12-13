---
name: new-mission
description: Start a new mission in city-alert-data (remote first) — task file skeleton, mission list entry hidden while in development, media folders, format, validate, hashes in v1/url.json — and list what is left outside the data repo (web, paid, workspace). Use when the user wants to prepare, start or add a new mission ("paruošk naują misiją", "pradėkime Kėdainių burtininką", "nauja misija"), or types /new-mission <code> [title].
---

# New mission

The process is in [docs/missions.md](../../../docs/missions.md) (read it first). This skill does step 1 there: the mission exists remotely in `city-alert-data`, hidden until it is ready. Nothing is committed or pushed (the user does git; `stage` is live content).

## Steps

1. **Ask only what is missing** (one question round, with a recommendation each):
   - code: lower case, `_` between words, language suffix for non-LT (`_en`, `_pl`, `_ru`); e.g. `kedainiu_burtininkas`;
   - title, city, start place and coordinates (or "later");
   - hidden how: `inDevelop` (admins see it in the app; recommended while building) or `private` (opened by a race code, for events);
   - the closest existing mission to copy settings from (wizard: `birzu_burtininkas` / `klaipedos_burtininkas`; check `v1/missions.json`).
2. **Check** the code is free: not in `city-alert-data/v1/missions.json`, `v1/tasks/`, `city-alert/config/missions/`.
3. **Mission entry** in `city-alert-data/v1/missions.json`, copied from the closest mission and changed: `code`, `title`, `city`, `location`, `start`, `startLocation`, texts emptied or marked TODO, `image` (cover name). Hidden while in development:
   ```json
   "active": false,
   "activeFromBuild": <first released build with spec 025 (inDevelop) / 027 (private)>,
   "inDevelop": true
   ```
   Read that build number from the `Status` of specs 025 / 027; if it is not recorded, ask. Never `active: true` together with `inDevelop`. Keep `folder` when the family shares one (`"wizard"`).
4. **Task file** `v1/tasks/<code>.json`: `[]` or a first task copied from the closest mission with its content cleared. No `_extended.json` unless the user asks (only for task types released builds must not get).
5. **Media**: create nothing large; say where files go: `v1/img/<folder>/<code>/…` for its own images (shared wizard art stays in `v1/img/wizard/`), audio `v1/audio/<folder>/…`, cover `v1/img/<cover>.webp`, optional start gallery `v1/preview/<code>/`.
6. **Run** in `city-alert-data`:
   - `node scripts/format-data.js`
   - `node scripts/validate.js v1/tasks/<code>.json` (an empty task list may warn; say so)
   - `node scripts/mission-hashes.js` — writes the hash and adds the code to `remoteMissions` for old builds; `--check` must pass.
   - Data tests offline (the repo has no vitest installed): `../city-alert/node_modules/.bin/vitest run --root . --config <scratchpad config including __tests__/**/*.test.ts, excluding hrefLinksValidation>` with the network block (`docs/testing.md`).
7. **Dev testing tip**: the dev app reads `city-alert/config/` by default (`DEV_MISSION_SOURCE: 'config'`). To play the new mission in dev before bundling, either run `/bundle-missions <code>` (copies it into the app) or set `DEV_MISSION_SOURCE: 'remote'` with `DEV_DATA_URL_OVERRIDE` pointing at a local server of `city-alert-data`.
8. **Report**: files changed, what the user fills in next (tasks, texts, media), and the checklist for later — only the items that apply:
   - released: `"active": true`, remove `inDevelop` / `private` / `activeFromBuild`, run `mission-hashes.js`, push;
   - public on the web: `generate_public_mission.py --mission <code>`, `missionsContent.ts`, `missionBundles.ts`, landing + `<code>Content.ts` for wizard missions (not for private missions);
   - paid: `city-alert-backend/src/config/ticketMissions.ts` + `city-alert-web/src/config/pricing.ts`;
   - workspace route map: copy into `city-alert-workspace/public/missions/` (+ `missions.json`);
   - in the next app build: `/bundle-missions <code>`.
