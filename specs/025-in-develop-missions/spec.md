# In-development missions (admins only)

**Created**: 2026-12-10
**Status**: Done: committed in `fa30a19` (city-alert `prod2`, pushed), checked on a device (owner, 2026-12-11). `inDevelop` is set in `city-alert-data` when needed (e.g. letting someone test an unfinished mission); no mission uses it yet
**Priority**: Low — a convenience for testing real missions on real devices; no deadline
**Input**: "noriu rodyti misijas kur active <> true … naujas parametras `inDevelop`, by default false, jei true misiją rodome tik adminams; sync ir panašiai visiškai nesikeičia"

## 1. Goal

An admin (QA / owner account) sees missions that are still being made, in the normal list and on the map, and can play them on a phone. Players never see them. Nothing about sync, cache or downloads changes.

## 2. What exists today (checked in code, 2026-12-10)

**One visibility rule.** `isMissionVisible(mission, build)`: `active === true`, or `activeFromBuild` is a positive integer and `build >= activeFromBuild` (`city-alert/utils/missionVisibility.ts:10-14`). A dev build counts as newer than any release (`currentAppBuild`, `:30`). Spec 013 §5.1 introduced it so PL/RU missions can ship early, hidden from released builds.

**Who uses it**
- Sync drops invisible missions before caching, so only visible ones get tasks and images (`services/dataSync.ts:347`).
- Mission list: `activeChallenges` for every tab (`app/challenges/index.tsx:162`), and a guard on tap (`:236`).
- Map: `mapMissionsFor(cachedChallenges, language, appBuild)` (`app/challenges/index.tsx:181`, `utils/missionClusters.ts:120-125`).
- Card: only greys itself out when not visible (`components/MissionCard.tsx:43`). It is rendered from the already filtered list, so it needs no change.

**Admin.** `useAuthStore` `user.admin` (`store/useAuthStore.ts:13`, = `auth_users.is_test`). `app/challenges/index.tsx:96` already reads `user`. The auth store uses zustand `persist` (`:28`); whether `user` is in its `partialize` was not checked (guess: yes, because the app opens signed in offline).

**Other ways to reach a cached mission (all look it up in `cachedChallenges` without the visibility rule)**
- Race code: `app/race/code/[raceCode].tsx:16`, `components/RaceCodeCard.tsx:169`.
- Race create: `app/race/create/[challengeCode].tsx:31` (reached from the mission screen, so only for a mission the user can open).
- Direct route `/challenge/<code>`: `app/challenge/[id].tsx:121`; history: `hooks/useHistoryMissionLookup.ts:13`.

**Web and manager.** The web reads `active` strictly (`city-alert-web/src/components/MissionsList.tsx:67`, `missionDetailRoute.tsx:24`, `(lt)/misijos/[slug]/page.tsx:112`), so `active: false` hides a mission there. The manager: a grep for `active` in `city-alert-manager/src` found nothing relevant (not read further).

**Data today.** 9 of 32 missions in `city-alert-data/v1/missions.json` are not active: 4 PL/RU with `activeFromBuild: 161`, `soviets`, `worlde`, `test-virtual`, `test-geo`, `prague_wizard_en`.

## 3. Changes

### Data: `city-alert-data/v1/missions.json`

New optional key, default false:

```json
"active": false,
"activeFromBuild": <first build that contains this feature>,
"inDevelop": true
```

- **Old builds** (before this feature): `active: false`, no `activeFromBuild` match for them, so they hide the mission and do not sync it. They ignore `inDevelop`.
- **New builds:** `isMissionVisible` is true (build ≥ `activeFromBuild`), so sync downloads it unchanged. The list, map and tap guard show it only to an admin.
- **When the mission is finished:** `active: true`, delete `inDevelop` (and `activeFromBuild`).
- `activeFromBuild` must be **at least the first build that contains `isMissionListed`**. A lower number would show the mission to every player on a build in between.
- The same mission must not be `active: true` with `inDevelop: true`: released builds would show it to everyone.

### App: `city-alert` (`prod2`)

1. **Helper** in `utils/missionVisibility.ts`: `isMissionListed(mission, build, isAdmin)` = `isMissionVisible(mission, build) && (mission.inDevelop !== true || isAdmin)`. Only a real `true` counts as in development.
2. **Callers.**
   - `app/challenges/index.tsx:162` and `:236`: use `isMissionListed` with `isAdmin = !!user?.admin` (`user` is already a store selector, so the list redraws after sign-in).
   - `app/challenges/index.tsx:181` and `mapMissionsFor`: new `isAdmin` argument.
   - `services/dataSync.ts:347`: unchanged, keeps `isMissionVisible`.
   - `components/MissionCard.tsx`: unchanged.
3. **Types.** `inDevelop?: boolean` in `services/dataSync.ts` and the `MissionLike` of `missionClusters.ts` (`types/gameTypes.ts` has no `activeFromBuild` either, so it is left alone); add `'inDevelop'` to the key list in `scripts/format-data.js`, and `'activeFromBuild'`, which was missing there.

### Other repos

None. Web hides `active: false` already. Manager: shows the key later if wanted.

## 4. Tests

**Unit** (offline, vitest):
- `missionVisibility.test.ts`: `isMissionListed`. A normal active mission: visible to everyone. `inDevelop` with a matching build: visible to admin, hidden from non-admin. `inDevelop` with a lower build: hidden even for an admin. `inDevelop: "true"` (string) is not in development. `isAdmin` undefined counts as not admin.
- `missionClusters` test: `mapMissionsFor` drops an `inDevelop` mission for a non-admin and keeps it for an admin.
- `bundledMissions.test` (data rule): a mission with `inDevelop: true` has `active: false` and a positive integer `activeFromBuild`; `inDevelop` must be a boolean.

**Device check** (new build with the data change, two accounts):
- Admin: the mission is in the list and on the map, and can be started.
- Non-admin on the same build: not in the list or on the map.
- Old build: not shown.
- Sign out as the admin: the mission leaves the list without a restart.

## 5. Decisions

- 2026-12-10: a new key `inDevelop` on top of `active` + `activeFromBuild`, no change to sync, cache or settings — the owner's plan. It is simpler than an admin switch (no forced resync, no cache holding hidden missions for the next user).
- 2026-12-10: the rule is applied where missions are shown, not where they are synced.
- 2026-12-10 (assumption): `components/MissionCard.tsx` needs no change, since the list is filtered first.

## 6. Considered and not pursued

- Admin switch in the User info drawer that also makes sync include inactive missions: needs a forced resync, and the cache would keep the missions after sign-out. Heavier.
- `active: true` + `inDevelop: true`: released builds do not know the key and would show the mission to everyone.

## 7. Open questions

1. **Download.** Tasks and images of an in-development mission are downloaded on every phone with a new build (only hidden in the UI). Fine for "in progress", not for secret content (owner). *Recommended: accept.*
2. **Race code / deep link** (owner): a non-admin with a race code for an in-development mission can open and play it. *Recommended: leave it, it lets an admin test with someone else.* A guard there is a few lines if wanted.
3. **`activeFromBuild` number** (owner, at release time): the first build number that contains this change.
4. **Games of admins** (not checked): whether the backend counts an admin's game on an in-development mission in the normal statistics. Backend checks are not allowed on this machine; write the query for the owner if it matters.
5. **Dev build** (note): a `__DEV__` client counts as the newest build, but the mission is still hidden from a non-admin account there.

## 8. Built

2026-12-10, `city-alert` `prod2`, uncommitted:
- `utils/missionVisibility.ts`: `isMissionListed`. `utils/missionClusters.ts`: `mapMissionsFor(..., isAdmin = false)`. `app/challenges/index.tsx`: list, tap guard and map use `isAdmin = !!user?.admin` (the map memo has `isAdmin` in its deps). `dataSync.ts`: only the `inDevelop` type; sync unchanged. `MissionCard` unchanged.
- `scripts/format-data.js`: `inDevelop` and `activeFromBuild` keys.
- Tests: `missionVisibility.test` (6 new), `missionClusters.test` (2 new), `bundledMissions.test` (data rule).
- Checks: `npx vitest run` offline with the network block, 192 files passed (`hrefLinksValidation`, which fetches external links, left out); `tsc` 107 errors = the same as HEAD; eslint 0 errors.
- Left: set `inDevelop` / `activeFromBuild` on a mission in `city-alert-data` (the number must be the first build that contains this change); device check (§4); open questions §7.

2026-12-11: committed in `fa30a19` and pushed; checked on a device (owner). Data: used on demand, no mission has `inDevelop` yet (owner: when someone should test an unfinished mission).
