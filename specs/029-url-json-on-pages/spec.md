# url.json on Cloudflare Pages

**Created**: 2026-12-11
**Status**: Pushed 2026-12-13: city-alert-data `stage` 79a274c (2026-12-12, Pages serves `v1/url.json`), city-alert `prod2` d8f19a3 (with 028, 1.0.67 / 167), city-alert-manager `main` e10b4e5. Dev build on Android read url.json from Pages; release-build device check pending (§4: Pages blocked → GitHub, airplane mode)
**Priority**: Medium: `url.json` and the content it describes are published by two hosts at different times; the mission hashes of spec 028 depend on them agreeing
**Input**: "kažkada diskutavome apie url.json perkėlimą į cloudflare iš github. realiai užtektų perkelti į v1 folderį. tik tokiu atveju reikia fallback ir reikia sync'o tarp šių dalykų … kol kas prie to (city-alert-data.pages.dev) ir liekame"

## 1. Goal

The app reads `url.json` from Cloudflare Pages, next to the content it points to, and falls back to GitHub. Pages publishes `url.json` and `v1/` in one deploy, so the hashes in `url.json` (spec 028) always match the files served beside them, and a broken `url.json` is stopped by the same content tests. Old builds keep reading the GitHub copy. The owner edits one file; a script keeps the second copy equal.

## 2. What exists today (checked 2026-12-11)

- The app fetches `${DEFAULT_BASE_URL}/url.json`, `DEFAULT_BASE_URL` = `https://raw.githubusercontent.com/sinedas/city-alert-data/refs/heads/stage` (`city-alert/constants/gameDefaults.ts:3`, `services/dataSync.ts` `fetchUrlConfig`), `?_t=` + `no-cache`, 3 s timeout (`CDN_JSON_TIMEOUT_MS`). Failure: built-in defaults, saved mission hashes, stored mission list (spec 028).
- Tasks, the mission list and media come from `baseUrl` / `mediaBaseUrl` = `https://city-alert-data.pages.dev` (`city-alert-data/url.json`).
- Pages publishes only `v1/`: build command `npm install && npm test && mkdir -p public && cp -R v1 public/` (spec 008 §Build settings), so `/v1/...` is served and the root `url.json` is not (`scripts/verify-host.js` lists it as a private path).
- Spec 008 FC-1: `url.json` is not protected by the deploy gate. Its out-of-scope note recommends a custom subdomain for the built-in address; the owner keeps `pages.dev` for now (2026-12-11).
- GitHub raw rate-limits unauthenticated requests (spec 008 §Problem).
- Readers of the root `url.json` besides the app: `city-alert-data` `scripts/mission-hashes.js`, `scripts/restructure-media.js`, `__tests__/helpers/paths.ts` (`missions.test.ts`), `city-alert-manager` `src/lib/missionVersions.ts`, `src/lib/missionCompare.ts`.
- Old builds read only the root `url.json` on GitHub; they must keep working.

## 3. Changes

### `city-alert-data`

1. **One source:** `v1/url.json`, edited by hand. The root `url.json` becomes a copy for old builds and the app's fallback.
2. `scripts/mission-hashes.js` reads and writes `v1/url.json` (hashes as in spec 028), then writes the same content to the root `url.json`. `--check` also fails when the two differ.
3. `pre-commit` already runs `--check`, so a hand edit of only one file is refused with the command to run.
4. Readers move to `v1/url.json`: `__tests__/helpers/paths.ts` (`URL_JSON`), `scripts/restructure-media.js`. A data test checks the root copy equals `v1/url.json`.
5. `scripts/verify-host.js` keeps the root `url.json` private; `v1/url.json` is served like every `v1` file.

### `city-alert`

1. `constants/gameDefaults.ts`: `URL_CONFIG_URLS = ['https://city-alert-data.pages.dev/v1/url.json', `${DEFAULT_BASE_URL}/url.json`]` (Pages first, GitHub fallback). `DEFAULT_BASE_URL` stays as the content fallback.
2. `services/dataSync.ts` `fetchUrlConfig`: start the Pages request; if it fails (HTTP error, invalid JSON, network error) or has not answered after `URL_CONFIG_FALLBACK_DELAY_MS` (1.5 s), also start the GitHub request; use the first valid answer. Total wait stays within `CDN_JSON_TIMEOUT_MS` (3 s) per request, so offline costs about 3 s as today, not 6 s. Log which source answered; add it to the ⚡ Timings `url.json` part.
3. `DEV_DATA_URL_OVERRIDE`: read `<override>/v1/url.json`, falling back to `<override>/url.json`.

### `city-alert-manager`

- `missionVersions.ts` / `missionCompare.ts` read `v1/url.json` (with the root as fallback). Their move to hashes (spec 028 §8) is separate.

### Deploy order

1. `city-alert-data`: add `v1/url.json` and the script change, push. Pages now serves it; old builds and current builds still read GitHub (the copy is equal).
2. `city-alert`: the next build reads Pages first.
No app or backend downtime; a rollback is reverting the app change (GitHub keeps working).

## 4. Tests

**`city-alert-data`**: the script writes both files equal; `--check` fails when only one is edited; `paths.ts` reads `v1/url.json`.

**`city-alert`** (vitest, offline, network block, mocked fetch):
- Pages answers → used, GitHub not requested.
- Pages fails (HTTP 404 / network error) → GitHub answer used.
- Pages slow (> 1.5 s) and GitHub answers → GitHub used; Pages slow and GitHub fails → Pages answer used when it arrives within its timeout.
- Both fail → offline path as today (saved hashes, stored list), within about 3 s.
- `DEV_DATA_URL_OVERRIDE` → `<override>/v1/url.json`.

**Device check**: a fresh install loads missions (Pages); with Pages blocked (e.g. wrong `URL_CONFIG_URLS` in a dev build) the app still loads via GitHub; airplane mode → the launch waits about as long as before.

## 5. Decisions

- 2026-12-11 (owner): built-in address `https://city-alert-data.pages.dev` for now; a custom subdomain can replace it later (needs an app release then).
- 2026-12-11 (assumption): `v1/url.json` is the edited source and the root is generated, so the copy old builds read can never drift.
- 2026-12-11 (assumption): fallback starts after 1.5 s or on failure (not strictly after the first request), so offline launches do not get slower.

## 6. Considered and not pursued

- **Keep editing the root and copy into `v1`**: works the same, but the file players' new builds read would be the generated one; editing the primary is clearer.
- **GitHub first, Pages fallback**: keeps the deploy-timing gap and the rate limit as the normal path.
- **Custom subdomain now**: recommended by spec 008, postponed by the owner.

## 7. Open questions

None.

## 8. Built

**Pushed 2026-12-13:** city-alert `prod2` d8f19a3, city-alert-manager `main` e10b4e5; data 79a274c on 2026-12-12. The "uncommitted" notes below are history.

**2026-12-12, uncommitted** (owner: city-alert part now, on top of the uncommitted spec 028 changes).

`city-alert-data`:
- `v1/url.json` added (copy of the root `url.json`, now the one to edit).
- `scripts/mission-hashes.js`: reads and writes `v1/url.json`, writes the same text to the root `url.json`; `--check` also fails when the root copy differs or is missing ("Edit v1/url.json only").
- `pre-commit`: message names both files. `__tests__/helpers/paths.ts`: `URL_JSON` = `v1/url.json`, `URL_JSON_ROOT_COPY`. `scripts/restructure-media.js`: reads `v1/url.json`, writes both.
- `__tests__/missionHashes.test.ts`: repo hashes read from `v1/url.json`; root equals `v1/url.json`; the script run on a temp copy (writes both equal, `--check` fails on a root-only or v1-only edit or a missing root, the script restores the root).
- `scripts/verify-host.js` unchanged (root `url.json` stays private; `v1/url.json` is checked like every `v1` file).

`city-alert`:
- `constants/gameDefaults.ts`: `UrlConfigSource`, `URL_CONFIG_SOURCES` (Pages `v1/url.json`, GitHub root), `URL_CONFIG_FALLBACK_DELAY_MS` 1500, `devUrlConfigSources(devDataUrl)`.
- `services/dataSync.ts`: `requestUrlConfig` (one request, HTTP error / non-object body = failure), `loadUrlConfig(sources)` (fallback on failure or after the delay, first valid answer wins), `fetchUrlConfig` returns the source label (or null); ⚡ Timings part `url.json (<label>)`.
- Tests: new `__tests__/unit/services/urlConfigFallback.test.ts` (fake timers, all §4 cases); `missionHashSync.test.ts` dev override now serves `v1/url.json`; `syncDataTimings` / `loadTimingsPanel` regexes take the label.

`city-alert-manager`: `src/lib/missionVersions.ts` reads `v1/url.json`, root as fallback (`missionCompare.ts` only mentions url.json in a comment).

Docs and skills: `docs/architecture.md`, `environments.md`, `deployment.md`, `missions.md`; skills `bundle-missions`, `new-mission`.

Differs from §3: each request keeps its own 3 s timeout, so with a hanging network (no answer, no error) the wait is up to 1.5 + 3 = 4.5 s; an offline launch with immediate errors (airplane mode) fails at once, as before.

Checks (offline, network block):
- city-alert-data: 7 files / 1171 passed, 1 skipped (city-alert's vitest with `NODE_PATH`; `hrefLinksValidation` left out); `mission-hashes.js --check` and `pre-commit` exit 0.
- city-alert: vitest 205 files / 4466 passed; 1 failed = `hrefLinksValidation` (external links, blocked by the network block); tsc 106 (baseline); eslint 0 errors (1 old warning, `getMediaBaseUrl` unused in `dataSync.ts`).
- city-alert-manager: tsc 0 errors.

**2026-12-12, pushed:** city-alert-data `stage` 3dbe982 (the change, with a stray space in `v1/url.json` `baseUrl`, so the two copies differed) and 79a274c (fixed; pushed copies equal, `--check` passes). The repo's `pre-commit` did not run on the owner's Mac: `core.hooksPath` points to the global ggshield hooks and `.git/hooks/pre-commit` is not installed, so neither the 028 hash check nor the copy check guards commits there. The Pages build would run the same tests, but spec 008 still lists "the content tests do not block the Pages deploy" as open, so nothing guards them for sure.
Dev build (Android, `DEV_MISSION_SOURCE: 'config'`): `url.json from Pages`, Pages answered in about 0.2–0.5 s; the ⚡ part `url.json (Pages)` 1.3–1.9 s also covers applying url.json, where Metro bundled the dynamically imported modules on first use (dev only).

Left:
- `node scripts/verify-host.js https://city-alert-data.pages.dev` (open machine).
- Commit city-alert (028 + 029 together) and city-alert-manager; release-build device check (§4: fresh install, Pages blocked → GitHub, airplane mode).
- The pre-commit hook on the owner's Mac (see above).

