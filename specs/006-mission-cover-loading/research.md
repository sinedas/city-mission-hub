# 006 Mission Cover Loading — Research and Backlog

**Status**: Done — cover shown when cached, CDN fallback, bundled covers (`missionCoverLoader`); released in prod2. (status updated 2026-12-03)

Mission cover images (the `image` of each mission in `missions.json`, shown in the
mission list and on the mission start screen) sometimes do not appear, or appear
only after a long delay. The mission start screen is the main sales screen, so a
missing cover there costs conversions.

Repo: `city-alert`. Code references below were checked on branch `reactmap`
(2026-10-27); line numbers may drift, function names are given for stability.

## Observation (2026-10-27, iPhone, fresh build)

- Mission list: the Tuskulėnų vaiduoklis card showed the placeholder (🎯) instead of
  its cover.
- Mission start for the same mission: the gallery thumbnails loaded, the first one
  (the mission cover) did not. It appeared after roughly a minute.
- General impression: cover loading is unpredictable and sometimes seems to stall.

No device logs were captured, so the exact cause of the one-minute delay is not
confirmed (see Open questions).

## How cover loading works today

1. **Sync** — `services/dataSync.ts` loads mission tasks first (budget
   `SYNC_TOTAL_BUDGET_MS = 10_000`, `constants/gameDefaults.ts:50`), then
   prefetches cover images with the remaining time ("Step 4A",
   `services/dataSync.ts:523`, call at `:536`).
2. **Prefetch** — `prefetchAllChallengeImages()` (`services/imageCache.ts:171`)
   hands every cover to `prefetchChallengeContent()` → `downloadContentInChunks()`
   (`services/contentCache.ts`): batches of `MAX_CONCURRENT_DOWNLOADS = 4`
   (`services/contentCache.ts:22`), per-file wait `MEDIA_DOWNLOAD_TIMEOUT_MS = 5_000`
   (`constants/gameDefaults.ts:38`). A timed-out transfer keeps running in the
   background and lands in the cache later.
3. **Download** — `downloadContent()` calls
   `FileSystem.downloadAsync(remoteUrl, tempPath)` (`services/contentCache.ts:150`),
   writes to `.tmp`, then moves the file into the cache.
4. **Display** — `getContentSourceForDisplay()` (`services/contentCache.ts:351`)
   returns the cached file if it exists, otherwise the remote CDN URL
   (`:373`). Used by:
   - `components/MissionCard.tsx` — `getImageSourceForDisplay('', mission.image)`
     (`:63`), React Native `Image`, `onError={() => setImageError(true)}` (`:101`).
   - `app/challenge/[id].tsx` — `getImageSourceForDisplay('', challenge.image)`
     (`:410`).

Volume: 23 active missions reference about 17 unique cover files, about 4 MB in
total by mission (2.8 MB unique). Largest: `ona.webp` 381 KB, `lagaminas.webp` 252 KB.

Media URL: `url.json` → `mediaBaseUrl` = jsDelivr `@stage`. Measured 2026-10-27:
`v1/img/tuskulenaiv2.webp` 200 in ~1.1 s (cache HIT), `v1/img/ona.webp` ~1.0 s.
The CDN itself was not slow at measurement time.

## Findings

### F-1 Display decides the source once and never updates (HIGH, confirmed in code)

`MissionCard` and the mission start screen resolve the source once, on mount:
cached file if present, otherwise the remote URL. When the prefetch finishes a few
seconds later, nothing tells the screen, so it keeps waiting on its own remote load.

If that remote load fails, `MissionCard` sets `imageError` and shows the 🎯
placeholder for the rest of the card's life — no retry, no switch to the cache file
that may already exist. This explains a missing cover in the list regardless of
network quality.

Side effect: while the prefetch runs, the same file is also downloaded a second
time by the screen's remote load.

### F-2 iOS downloads use a background URLSession (LOW, confirmed in code)

`expo-file-system` legacy `downloadAsync` defaults to `sessionType = .background`
(`node_modules/expo-file-system/ios/Legacy/FileSystemLegacyRecords.swift:44`),
which creates `URLSessionConfiguration.background(...)`
(`.../Legacy/NetworkingHelpers.swift:16`). Our code never overrides it.

Assessed impact for covers: small. Apple starts background-session tasks promptly
when they are created while the app is in the foreground; scheduling and deferral
apply when the app is suspended. The only clear effect is per-task overhead and
transfers continuing after the app is left (which is useful for task content).
An earlier assumption that this causes the one-minute delay was overstated.

Decision: do not change the session type for now.

### F-3 First launch depends entirely on the network (MEDIUM)

With an empty cache, every cover comes from the CDN. Two files cover a large share
of missions:

| File | Size | Used by |
|---|---|---|
| `kuprine.webp` | 177 KB | 6 missions (all "Fėjos kuprinė" LT/EN) |
| `lagaminas.webp` | 252 KB | 4 missions (Bernardinų LT/EN, Biržų burtininkas) |

Together ~430 KB for 10 of 23 mission covers.

## Decisions

- **D-1** Fix F-1 first: screens must pick up a cover as soon as it is cached, and
  retry a failed remote load instead of giving up.
- **D-2** Keep the download session type as is (F-2).
- **D-3** ~~Bundle only `kuprine.webp` and a generic suitcase.~~ Changed 2026-10-30:
  bundle **all** current mission covers in the app — user experience on the sales
  screen outweighs app size at this stage. Lookup order for a cover: bundle → cache
  → CDN, matched by file name. Cover files are renamed when their look changes
  (e.g. `tuskulenaiv2.webp`), so a new name falls through to cache/CDN and a stale
  bundled image is never shown.
- **D-5** Re-encode covers before bundling (2026-10-30). Measured on `city-alert-data`
  `stage` (27 missions, 14 unique covers, 2 205 KB): cwebp `-q 75 -m 6 -sharp_yuv`
  → 1 573 KB (q80 1 908 KB, q65 1 341 KB); differences not visible at 1:1 crop.
  `ona.webp` barely shrinks (380 → 304 KB, detailed photo). Re-encoded files also
  go to the CDN (faster first launch); same look, so no rename needed. Final
  quality (75 recommended) not confirmed yet.
- **D-6** Soviets covers: `soviets3.webp` (colour, 92 KB, mission `soviets3`) and
  `sovietsv3.webp` (pencil version of the same drawing, 191 KB, mission `soviets2`).
  Merging into one saves 130–190 KB but changes one mission's look — open (Q-4).
- **D-4** The generic suitcase also serves as the fallback cover while a mission's
  real cover is not available yet; it is replaced as soon as the real cover is
  cached (depends on D-1).

## Backlog

1. **Cover becomes visible when cached (F-1, D-1)** — code done 2026-10-30, device
   check pending (item 5).
   - `services/contentCache.ts`: `subscribeContentCached()` fires after a file is
     moved into the cache; downloads of the same local path share one promise (a
     retry joins a running prefetch instead of writing the same `.tmp`);
     `ensureContentCached()` caches one file now.
   - `services/missionCoverLoader.ts` (no React): cached file or CDN URL; switches
     to the cached file when the prefetch writes it, unless the CDN image already
     loaded; after a failed load downloads into the cache with retries
     `COVER_RETRY_DELAYS_MS = [0, 3 s, 10 s]`, then `failed`.
   - `hooks/useMissionCover.ts` → `MissionCard` (placeholder 🎯 while loading or
     after final failure) and `app/challenge/[id].tsx` → `MissionStartScreen`
     (`onHeroLoad` / `onHeroError`; `FitImage` got `onError`).
   - Not changed: `before-team-name` (same cover, reached after the start screen,
     so already cached).
   - Tests (not run): `__tests__/unit/services/missionCoverLoader.test.ts`,
     `__tests__/unit/services/contentCacheEvents.test.ts`.
2. **Diagnostics** — log at `info` level when a cover is shown from the CDN because
   it is not cached yet (today `debug` in `getContentSourceForDisplay`), with the
   file name, so the next stall can be explained from device logs. Complexity: LOW.
   Done for covers in `missionCoverLoader` (CDN fallback, failed load, give-up).
3. **Bundled covers (F-3, D-3, D-5)** — code done 2026-10-30, device check pending.
   Re-encoding and renaming in `city-alert-data`: user.
   - Sync: `npm run covers:sync` / `scripts\sync-mission-images.bat [data path]`
     (`scripts/sync-mission-images.js`, default `../city-alert-data`, prints its
     branch). Covers = `image` of every mission in data `v1/missions.json` + app
     `config/missions.json`; copies `v1/img/<file>` → `assets/images/covers/`,
     removes unreferenced files, fails on a missing file; regenerates
     `utils/bundledCovers.ts` (`require` table, UI only) and
     `utils/bundledCoverNames.ts` (names only, so the store/prefetch never imports
     image files). Re-run after changing covers in the data repo, before a build.
   - Lookup bundle → cache → CDN in `services/missionCoverLoader.ts`
     (`getBundledCoverSource`: `Image.resolveAssetSource` → `{ uri }`, so screens
     keep one source shape); a bundled image that fails to load falls back to the
     cache download retry. `prefetchAllChallengeImages` skips bundled covers.
   - `before-team-name` now uses `useMissionCover` too (it would otherwise hit the
     CDN, as bundled covers are no longer cached).
   - First run 2026-10-30 (data `stage`, not yet re-encoded): 14 covers, 2 205 KB.
   - Device check: covers show offline on a fresh install (airplane mode), Android
     release build (resource-name URIs) and iOS; `expo-image` on the start screen.
4. **Generic suitcase fallback (D-4)** — use the bundled suitcase instead of the 🎯
   placeholder while a cover is unavailable. Scope per Open question Q-2.
   Complexity: LOW.
5. **Verify on device** — fresh install, slow network (Network Link Conditioner),
   list + mission start; check that covers appear without reopening screens.

## Open questions

- **Q-1** (less relevant since all covers are bundled — only for missions published
  after a build) Which file is the "generic" suitcase: `lagaminas.webp` (Bernardinų,
  252 KB), `zveryno_lagaminas2.webp` (217 KB), or a new neutral image, so that
  unrelated missions (Tuskulėnai, London) do not show the Bernardinai wizard's
  suitcase as a placeholder?
- **Q-2** Where is the suitcase fallback shown: mission list only, or also the
  mission start cover? Recommendation: list only; on the sales screen a neutral
  background is safer than another mission's artwork.
- **Q-4** Soviets: keep both covers, or use one (which) for both missions (D-6)?
- **Q-3** Cause of the one-minute delay on the mission start cover — not confirmed.
  Needs device logs (backlog item 2) on the next occurrence.

## Related

- Mission start redesign (gallery, cover with title overlay, sticky start button):
  `components/mission/MissionStartScreen.tsx` on the mission start work branch.
  Gallery images (`v1/preview/<mission>/`) are loaded on screen open via
  `hooks/usePrefetchedImages.ts` and are not part of the sync prefetch.
- Note: `v1/preview/*` returned 404 on jsDelivr `@stage` on 2026-10-27 — the gallery
  files have not been pushed yet.
