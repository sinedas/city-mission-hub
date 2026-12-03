# Mission Start Prefetch Specification

**Feature Branch**: `015-mission-start-prefetch`
**Created**: 2026-11-24
**Status**: §3.2 worker pool + `image prefetch` / `audio prefetch` ⚡ timing implemented 2026-11-24 (uncommitted; tests `__tests__/unit/services/contentCacheDownloadPool.test.ts`). Device comparison done 2026-11-24 (`compare/README.md`): 60 images ~3.6 s old → ~2.4 s new on Wi-Fi, map not slower. §3.1 not started; its baseline is `check` ≈ 180–260 ms for 61 files.
**Priority**: Low (the app already feels smooth; this trims waiting, it fixes no visible bug)
**Input**: Brainstorm on what slows the app at mission start (circle, tasks, GPS start, parallel image loading into cache) and which cheap wins exist.

---

## 1. Goal

At mission start the in-game prefetch (`triggerContentPrefetch` → `prefetchChallengeContent`) checks and downloads all task images and audio. Make it start downloading sooner and finish sooner, without raising the peak load and without touching the map.

## 2. Current behaviour (checked in code)

Prefetch starts on mount of `app/team-name-intro.tsx:102` (missions with `teamName`), or in `setChallengeData` (`store/useGameStore.ts:1590`) for missions without it. Start images (after-team-name, extra photos intro, album) are put first in the queue (`services/imageCache.ts` `prefetchChallengeImages`).

`services/contentCache.ts` `prefetchChallengeContent`:

1. **Cache check, one file at a time** (`contentCache.ts:378`):
   ```ts
   for (const contentPath of contentPaths) {
     const isCached = await isContentCached(contentType, challengeCode, contentPath);
     ...
   }
   ```
   `isContentCached` is one `FileSystem.getInfoAsync` (`contentCache.ts:102`). A wizard mission has ~57 images, so ~57 JS ↔ native round trips in a row before the first download starts. Runs on every start, cached or not.
2. **Download in chunks of 4** (`downloadContentInChunks`, `MAX_CONCURRENT_DOWNLOADS = 4`, `contentCache.ts:22`, `:294`): each chunk waits for its slowest file, then `setTimeout(100)` before the next chunk (`contentCache.ts:337`, comment: "avoid overwhelming the server"). 57 files = 15 chunks = ~1.4 s of pure sleep, plus idle slots at the end of every chunk.

### Native side (expo-file-system 19.0.21, expo-modules-core 3.0.29)

Native async functions of all Expo modules run **serially**:
- iOS: default queue `DispatchQueue(label: "expo.modules.AsyncFunctionQueue")`, serial (`expo-modules-core/ios/Core/Functions/AsyncFunctionDefinition.swift:19`); `getInfoAsync` sets no `runOnQueue`.
- Android: `appContext.modulesQueue`, one `HandlerThread("expo.modules.AsyncFunctionQueue")` (`expo-modules-core/android/.../AppContext.kt:66`).

The native `stat` itself takes microseconds. Most of the per-call cost is the round trip (JS thread → native queue → back → JS thread picks up the result). Issued one by one, each round trip is waited for; issued together, the native queue works through them back to back and the round trips overlap. So parallel checks help even though the native queue is serial.

## 3. Changes

### 3.1 Parallel cache check (stage 1)

`prefetchChallengeContent` only; `isContentCached` unchanged.

```ts
// One await per file serialised the JS <-> native round trips; issued together
// they overlap (the native stat itself is microseconds).
const checkStartedAt = Date.now();
const cachedFlags = await Promise.all(
  contentPaths.map((contentPath) => isContentCached(contentType, challengeCode, contentPath))
);
const uncachedFiles = contentPaths.filter((_, index) => !cachedFlags[index]);
const skipped = contentPaths.length - uncachedFiles.length;
recordTiming(
  `${contentType} cache check`,
  Date.now() - checkStartedAt,
  `${contentPaths.length} files, ${skipped} cached`
);
```

- **Order kept**: `Promise.all` returns results in input order, `filter` walks the original list → start images stay first.
- **Errors**: `isContentCached` already catches and returns `false`, so `Promise.all` cannot reject; worst case a file is downloaded again (same as today).
- **Measurement**: `recordTiming` (`utils/loadTimings.ts`) shows the line in the ⚡ panel and logs `[timing] image cache check X ms 57 files, 57 cached`. Add the `recordTiming` to the current loop first, read it on a device, then switch to `Promise.all` and read again.
- `contentCache.ts` does not import `loadTimings` today; it pulls in `AsyncStorage`, so unit tests may need a mock for it.
- Side effect: 57 calls briefly occupy the shared Expo queue; other Expo native calls at that moment wait a few ms longer.

Rejected alternative: one `readDirectoryAsync` per mission folder + `Set` lookup. Faster still, but content paths can contain subfolders (`shared/england/...`), so it needs more care for little extra gain.

### 3.2 Worker pool instead of chunks (stage 1)

Replace the chunk loop in `downloadContentInChunks` with a queue of `MAX_CONCURRENT_DOWNLOADS` workers: as soon as one file finishes, the next starts. Drop the 100 ms pause.

```
now:   in flight 4 4 3 2 1 · 100 ms pause · 4 4 3 1 · pause · ...
pool:  in flight 4 4 4 4 4 4 4 ... 3 2 1 (only at the very end)
```

- **Peak load unchanged**: never more than 4 downloads at once in both cases. Same work (same files, same bytes), done without gaps, so shorter.
- **JS thread**: per file a few short `await`s (`getInfoAsync`, `downloadAsync`, `moveAsync`) and a log line, same count as today. The transfer itself runs natively (URLSession / OkHttp).
- **Network**: the one real difference. Today the gaps leave the link free for map tiles and the `startGame` call; with the pool 4 streams hold it for the whole (shorter) prefetch. On a weak connection map tiles may load a bit slower during those seconds. If that shows on a device, lower `MAX_CONCURRENT_DOWNLOADS` to 3.
- **Server**: Cloudflare Pages; 4 parallel requests per phone are nothing, the "overwhelming the server" reason for the pause does not apply.
- Keep: order of the queue (start images first), `perFileTimeoutMs` behaviour for cold start (`prefetchAllChallengeImages`), progress callback, `completed` / `failed` counts.
- Add a `recordTiming` for the whole prefetch (`image prefetch`, detail: downloaded / failed / skipped) to compare before and after.

## 4. Expected effect (simulation, 2026-11-17)

Real `contentCache.ts` run in vitest against a fake `expo-file-system` on fake timers; Kauno burtininkas, 57 images, then 6.3 MB (`simulation/`; how to run in the file header). FS round trip assumed 3 or 10 ms, since the real value on a phone is unknown. Times in ms.

| Scenario | Now | 3.1 | 3.1 + 3.2 |
|---|---|---|---|
| All cached, 10 ms, parallel round trips | 580 | **10** | 10 |
| All cached, 10 ms, serial | 580 | 570 | 570 |
| 4G, first download starts | 590 | **20** | 30 |
| 4G, whole mission | 10 000 | 9 450 | **5 800** |
| Weak connection, whole mission | 33 200 | 32 600 | **20 000** |
| Weak connection, first file ready | 896 | **326** | 336 |

Reading it:
- Per §2 the real phone is close to the "parallel" rows: 3.1 saves roughly 0.2–0.6 s, both when cached (whole prefetch) and when not (first download starts that much sooner).
- 3.2 shortens the whole mission download by ~40 % on 4G. The model gives each stream a fixed speed, which overstates the gain on a bandwidth-bound link (4 streams share it). Certain in any case: the ~1.4 s of removed pauses and less waiting at chunk ends.
- For the start image (first in queue) 3.1 matters; 3.2 barely changes it.

Only device numbers (⚡ panel, §3.1 / §3.2 timings) confirm the gain.

## 5. Tests

New `city-alert/__tests__/unit/services/contentCachePrefetch.test.ts`, `expo-file-system/legacy` mocked as in the simulation:

1. All cache checks are issued before the first one resolves.
2. The download queue keeps the input order even when checks resolve in reverse order.
3. Cached files are skipped and counted in `skipped`.
4. A check that throws → that file is downloaded, others unaffected.
5. Pool: never more than `MAX_CONCURRENT_DOWNLOADS` downloads in flight; a new one starts as soon as one finishes (no waiting for the slowest of a group).
6. Pool: one failed download does not stop the rest; `completed` / `failed` correct.
7. Cold start path with `perFileTimeoutMs` still returns on time (existing `prefetchAllChallengeImages.test.ts` stays green).

## 6. Considered and not pursued

| Idea | Why not |
|---|---|
| Unsubscribe `app/index.tsx` from `lastKnownLocation` | `index.tsx` renders only an empty transparent `View` (`index.tsx:648`); the map is `GlobalMapView` in `_layout.tsx`, a separate `memo` with gated location selectors (`GlobalMapView.tsx:75`, `:82`). A re-render of `index.tsx` costs microseconds. Map not touched. |
| Start prefetch already on the mission detail screen | Moved to team-name on purpose so browsing missions does not download 10+ MB each (`city-alert/docs/content/IMAGE_PREFETCH_STRATEGY.md`). |
| Defer prefetch until the keyboard / transition is done (`InteractionManager.runAfterInteractions`) | `team-name-intro.tsx` has no `autoFocus`; only overlap is the ~300 ms screen transition. One line, effect too small to measure. Optional add-on to stage 1. |
| Fold `start()` `set()` calls into one, check double `startAlertCircle` | Unverified whether there is a double call; small gain. Revisit only if device timings point at `start()`. |
| GPS watch `Balanced` for the first seconds | Battery topic, not JS load. |

## 7. Later: wizard images (owner does this step by step)

Checked 2026-11-17 by md5 over `bernardinu_`, `kauno_`, `traku_`, `zveryno_burtininkas` and `wizard`:

| Identical in | Files | Size |
|---|---|---|
| all 5 folders | 45 | ~7.0 MB |
| ≥ 4 | 55 | ~8.4 MB |
| ≥ 2 | 92 | ~11 MB |

1. **Move the older wizard missions to the shared `wizard` folder** (Klaipėda and Biržai already use `folder: "wizard"`). Cache is per folder, so today a second wizard mission downloads the same ~7 MB again. Data change only, no release. Same name ≠ same file: `lazdele.webp`, `fotoalbumas.webp`, `daile.webp`, `sforca.webp`, `matematika.webp` and ~10 more differ between folders and need a mission-specific name first.
2. **Bundle the ~45 shared files in the app** (+~7 MB on a ~30 MB build, far from the 200 MB store limits). Helps the first wizard mission and weak connections most. Must be keyed by content hash (or folder + name), not by name like `BUNDLED_COVER_NAMES`, and prefetch must skip them (as `imageCache.ts:162` does for covers). Cost: changing a bundled image needs a release; rule: hash matches → bundled, else cache / remote.
