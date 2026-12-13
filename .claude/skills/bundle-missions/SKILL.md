---
name: bundle-missions
description: Ship missions inside the app before a build — copy their task files and list entries from city-alert-data into city-alert/config, regenerate the bundled imports and hashes, run the checks. Use when the user prepares an app build with new or changed mission content ("įdėk misiją į appsą", "subundlink misijas", "ruošiu naują build'ą", "nukopijuok iš city-alert-data"), or types /bundle-missions [code… | changed | all].
---

# Bundle missions

Step 3 of [docs/missions.md](../../../docs/missions.md). Bundled content means phones on the new build download nothing for these missions until the content changes again (spec 028). Nothing is committed (the user does git).

## Steps

1. **Which missions.**
   - Codes given: those.
   - `changed` (or nothing given): compare `city-alert-data/v1/url.json` `remoteMissionHashes` with `city-alert/constants/bundledMissionHashes.ts` and list the missions whose hashes differ, plus remote missions not bundled yet. Show the list with what differs (tasks / extended / new) and ask which to bundle. Skip missions that are `active: false` without `inDevelop` / `private` unless the user names them.
   - `all`: every mission in that comparison.
2. **Check the source is what will be published**: `git -C city-alert-data status --short v1/tasks v1/missions.json`. Uncommitted changes there would be bundled too: say so and ask.
3. **Copy and regenerate** in `city-alert`: `npm run bundle-missions -- <code> …` (copies tasks + extended + the list entry, regenerates `services/bundledMissionData.ts` and `constants/bundledMissionHashes.ts`). The bundled hashes must now equal `v1/url.json` for those missions: compare and report any that do not (the data repo has changes not run through `mission-hashes.js`).
4. **Covers**: `npm run covers:sync` (copies the list covers of every mission in both mission lists into `assets/images/covers/` and regenerates `utils/bundledCovers.ts` / `utils/bundledCoverNames.ts`, spec 006). Bundled covers are never downloaded. It fails when a cover is missing in `city-alert-data`: report that.
5. **Checks** (offline, network block, `docs/testing.md`): `node scripts/bundle-missions.js --check`, `npx vitest run` (leave out `hrefLinksValidation`), `npx tsc --noEmit` (baseline from CLAUDE.md, add none).
6. **Report**: missions bundled (new / updated), files changed (`config/missions/…`, `config/missions.json`, the two generated files, covers), test results, and anything left: a mission in the list but not active, missing media on the host, and that `city-alert-data` must be pushed before the build is released if it has unpushed changes.

To remove a mission from the bundle: delete its files from `config/missions/` and its entry from `config/missions.json`, then `npm run bundle-missions`.
