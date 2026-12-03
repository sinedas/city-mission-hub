# Old vs new download comparison (spec 015 §3.2)

`old-chunks.patch` puts the old fixed-chunk download (chunks of 4, wait for the slowest, 100 ms pause) back into `downloadContentInChunks`. The ⚡ timing stays, so both versions log the same line. Never commit with the patch applied.

```bash
cd city-alert
git apply ../city-mission-hub/specs/015-mission-start-prefetch/compare/old-chunks.patch      # old version
# ... measure ...
git apply -R ../city-mission-hub/specs/015-mission-start-prefetch/compare/old-chunks.patch   # back to new
```

## Measuring

Same phone, same network, same mission (e.g. Bernardinų burtininkas, 60 images). With `STORAGE_UTILS.clearStorage = true` in `constants/gameDefaults.ts` (dev only) every launch starts with an empty image cache, so every run is a first-play run.

1. Reload the app, start the mission, wait on the team name screen until the line appears.
2. Read the ⚡ panel or the log:
   ```
   [timing] image prefetch 6315 ms check 120 · download 6195 · 60 downloaded, 0 failed, 0 cached · bernardinu_burtininkas
   ```
   Also note `[timing] game map loaded … ms` (does the map get slower with the new version?).
3. 3 runs per version; the network varies.

| Run | Version | image prefetch ms | check | download | game map loaded ms |
|---|---|---|---|---|---|
| 1 | old | 5237 | 261 | 4976 | 858 |
| 2 | old | 3423 | 213 | 3210 | (line cut in paste) |
| 3 | old | 3683 | 230 | 3453 | 859 |
| 1 | new | 2664 | 177 | 2487 | 432 |
| 2 | new | 2080 | 228 | 1852 | 454 |
| 4 | old (after new 1–2, edge cache warm) | 3811 | 179 | 3632 | 446 |

### Result (2026-11-24, Wi-Fi, dev build)

Old run 1 (5237) is left out: probably a cold Cloudflare edge cache (URLs carry no cache-bust, `IMAGE_CACHE.imageBusting: false`), warmed by that run. The phone keeps no HTTP disk cache (`expo-file-system` OkHttp client has no `.cache()`, `FileSystemLegacyModule.kt:1002`) and the app cache is cleared before every run, so every run downloads all 60 files over the network.

| | Runs | image prefetch ms | download ms |
|---|---|---|---|
| old, warm | 2, 3, 4 | 3423 / 3683 / 3811 (mean ~3640) | 3210 / 3453 / 3632 |
| new | 1, 2 | 2664 / 2080 (mean ~2370) | 2487 / 1852 |

New is ~1.3 s (~35 %) faster for 60 images, in line with the simulation (~40 % on 4G). Old run 4 came after the new runs and stayed slow, so the edge cache does not explain the gap. Game map loaded stayed at 430–860 ms with both; no sign that 4 constant downloads slow it. Not measured: mobile network (expected to favour the pool more, since each request waits longer).

`check` is the sequential cache check (§3.1 not done yet). On an empty cache it is the delay before the first download starts; it is the baseline for §3.1.

First device run with the new version (2026-11-24, dev build via Metro, before the timing existed): 60 images in ~6.3 s (`Starting content prefetch` 39:59.214 → `image prefetch completed` 40:05.529), game map loaded 4397 ms (first since install). Not comparable with the old-version rows: a cold run (backend `POST /v1/game/start` 2032 ms vs 173 ms, first map 4.4 s vs 0.9 s, Google sign-in at the same time), so it is left out of the table.

Old run 1: `check 261` for 61 files (60 images, sequential) ≈ 4 ms per check, the §3.1 baseline.
