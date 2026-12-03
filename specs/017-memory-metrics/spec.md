# Memory and Load Metrics Specification

**Feature Branch**: `017-memory-metrics`
**Created**: 2026-12-02
**Status**: P1–P4 built 2026-12-02 (uncommitted, city-alert `prod2`); unit tests pass; native code not compiled yet — needs a new dev client (`npx expo run:android` / `run:ios` or an EAS development build). P5 (device runs §6) open. See §10.
**Priority**: Medium (no leak is known; this makes one visible before players hit it)
**Input**: Repeatedly creating native maps (missions map after every mission screen, route preview on every open) may not free memory. Measure memory in the app itself — the ⚡ panel and logs, not only `adb shell dumpsys meminfo` — for every map and the other heavy places, then decide what to fix.

---

## 1. Goal

1. Every native map (game, route preview, missions) reports when it is created and removed, how many of its kind exist, and the app's memory at that moment.
2. The app reads its own native memory (the same figures as `dumpsys meminfo` on Android, the footprint on iOS) — a small local native module (path B, chosen 2026-12-02).
3. A game can be followed over time: memory every minute, plus at the heavy moments (photo, route, mission start / end).
4. Low-memory signals from the OS and an app restart in the middle of a game are counted — the symptom players would actually see.
5. Fixed device procedures (§6) say what "no leak" means, so a result is yes / no, not a feeling.

Not a goal: fixing anything found (separate items after measuring); new npm dependencies.

## 2. What is measured today (checked in code)

| What | Where | Who sees it |
|------|-------|-------------|
| Map ready / loaded (mount → `onMapReady` / `onMapLoaded`), first since install / first this launch / again | `hooks/useMapLoadTiming.ts`; game map `NativeMapView.tsx:134`, route `NativeRouteMapView.tsx:61`, missions map | ⚡ panel *Timings* + `[timing]` log lines; always recorded |
| Missions map created / removed, `alive`, JS heap | `utils/mapInstances.ts` (016) | ⚡ panel *Timings* |
| Data sync, image / audio prefetch durations | `services/dataSync.ts:606`, `services/contentCache.ts:387` | ⚡ panel *Timings* |
| GPS watches started / stopped / active, fix gaps | `utils/gpsDiagnostics.ts` | ⚡ panel, `diag_gps_*` PostHog (Extra logging) |
| GPS updates, zustand updates, component renders | `utils/performanceMetrics.ts` | ⚡ panel, only with the Metrics switch |
| Persisted store write size | `createSizeLoggingStorage` (`utils/gameStatePersistence.ts:115`) | dev log only (`__DEV__`) |
| ANR, app hangs, stalls, app start, traces (10 % prod, 100 % stage) | `utils/sentry.ts` | Sentry |

Gaps: no native memory anywhere; game and route maps have no created / removed / alive; ⚡ *Timings* keeps only the last 20 entries (`MAX_ENTRIES`, `utils/loadTimings.ts:14`), so a 10× test pushes earlier rows out; the ⚡ panel needs an admin account (`PerformanceMonitor.tsx`: `metricsEnabled || (diagnostics.metrics && isAdmin)`); no OS memory warnings; no record of the app being killed in the background (camera).

## 3. Places to watch

Each: what lives there, why it could cost memory, what shows it.

### S1. Game map — long life, many marker changes
- One instance per game (`GlobalMapView`, `app/_layout.tsx:237`): mounted from `/team-name-intro` until the game ends, opacity 0 behind task / camera / pause screens (`GlobalMapView.tsx`). New instance per game (spec 005 item 30).
- A game lasts 30–120 min. Task markers are re-created on every status change (`key = task.id:status`, `NativeMapView.tsx:448`) — each a new native marker with a bitmap; the shrinking circle, player dot and Google's tile cache run for the whole game.
- Shows as: memory rising through a game; not back down after the game ends (map removed); `alive` > 1 after two games in a row.

### S2. Route preview — new map on every open
- `NativeRouteMapView` inside a native `Modal` on the mission screen (`app/challenge/[id].tsx:645`); created on open, destroyed on close (spec 005 item 30, measurement 30b never done).
- Shows as: memory up after each open / close that does not come back.

### S3. Missions map — new map after every mission screen
- Kept mounted (hidden) while the mission list screen is open; opening a mission replaces the screen (`router.replace`, `app/challenges/index.tsx`), so going list → mission → back creates a new map each time (spec 016).
- Shows as: memory step per round trip that does not come back; `alive` > 1.

### S4. Two maps at once
- Intended: never. The game map mounts on `/team-name-intro` and while a game is ACTIVE / PAUSED; the missions map is gone during a game; the route map lives in a modal on the mission screen.
- Not checked: whether the mission screen (route button) can be reached while a game is ACTIVE / PAUSED with the game map mounted underneath.
- Shows as: the sum of `alive` over all kinds > 1.

### S5. Images — decoded bitmaps
- `expo-image` (25 files) and React Native `Image` (34 files) for covers, task images, story screens, `ZoomableImage` (full image, `contentFit="contain"`), transformed photo results. Prefetch puts ~60 images of a wizard mission on disk (`services/contentCache.ts`, spec 015) and `usePrefetchedImages` calls `Image.prefetch` (memory cache).
- Decoded size = width × height × 4 bytes: a 2000 × 1500 picture is 12 MB in memory however small the file is.
- Shows as: *Graphics* / *Native Heap* growing per task screen opened; high after the story screens.

### S6. Photo tasks — the heaviest moment
- System camera via `expo-image-picker` (`components/task/PhotoValidationInput.tsx`, `hooks/useArchivePhotoCapture.ts`). On Android the app goes to the background while the camera is open; on a low-memory phone the OS may kill the app process and restart it when the camera returns.
- After the shot: `ImageManipulator.manipulateAsync` resize (`utils/imageProcessing.ts:63`) decodes the full photo (12 MP ≈ 48 MB), then `fetch(photoUri).blob()` reads the file into memory for the upload (`PhotoValidationInput.tsx:195`, `services/archiveApi.ts:58`).
- Shows as: peak memory around the photo; a cold start while a game is ACTIVE right after a camera open.

### S7. Audio
- `expo-av` `Audio.Sound.createAsync` / `unloadAsync` on unmount (`components/task/AudioPlayer.tsx:24`, `:50`). Looks correct; `expo-av` is deprecated since SDK 53 (replacement `expo-audio`) — note only.
- Shows as: memory step per audio task that stays.

### S8. Timers and polling
- Per-task timers in the store (`store/useGameStore.ts:1300`), circle shrink (`:1460`), photo validation polling (`hooks/usePhotoValidationPolling.ts:146`, `usePhotoValidationAutoResume.ts:200`, store `setPollingInterval`), archive slot polling (`hooks/useArchiveSlotPolling.ts`). A timer left running after its screen or game costs little memory but keeps work (and network) going.
- Shows as: pollers still active after the game ended.

### S9. JS heap over a game
- Store objects grow with answers, attempts, timers; logs; PostHog queue. Hermes reports the heap (`HermesInternal.getInstrumentedStats().js_heapSize`, used in `utils/mapInstances.ts`).
- Shows as: JS heap rising steadily over a game while native memory is flat.

### S10. GPS — already covered
- `utils/gpsDiagnostics.ts` (spec 005 items 10, 11). Only listed so the summary (§4.3) can show watch counts next to memory.

## 4. What to build (when approved)

### 4.1 Native memory module (path B)
Local Expo module `city-alert/modules/app-memory` (autolinked from `modules/`; `expo-modules-core` ships with Expo; `android/` / `ios/` are generated, so the module is the git source). No npm dependency.

`getMemorySnapshot(): MemorySnapshot | null` — synchronous, cheap enough for once a minute:

| Field | Android | iOS |
|-------|---------|-----|
| `totalMb` | `Debug.MemoryInfo` `summary.total-pss` | `task_vm_info.phys_footprint` (Xcode "Memory") |
| `graphicsMb` | `summary.graphics` | — |
| `nativeHeapMb` | `summary.native-heap` | — |
| `javaHeapMb` | `summary.java-heap` | — |
| `jsHeapMb` | Hermes, from JS | same |

Same figures as `dumpsys meminfo` App Summary, so a reading can be checked against `adb` once. JS wrapper `utils/memorySnapshot.ts` uses `requireOptionalNativeModule`: builds without the module return `null` and every caller still works. Needs a new dev client / store build.

Optional in the same module: OS low-memory signals — Android `ComponentCallbacks2.onTrimMemory(level)`, iOS `UIApplication.didReceiveMemoryWarningNotification` — as an event to JS.

### 4.2 Map lifecycle for every map
Generalize `utils/mapInstances.ts` into `useMapLoadTiming` (it already wraps all three maps): on mount / unmount record `<map> created / removed #n · alive n · <memory>`; ready / loaded rows also get the memory. Sum of `alive` over all kinds in the ⚡ panel header (S4).

### 4.3 Memory over a game
While a game is ACTIVE: a snapshot every 60 s into a small ring buffer (e.g. 180 samples = 3 h). Plus snapshots at fixed moments: mission start, game end, map created / removed, route open / close, camera opened / returned, photo resized, photo uploaded, story screen opened.

### 4.4 ⚡ panel
New *Memory* section: now · at app start · peak (with when) · trend of the game samples (first / min / max / last); button *Snapshot* (adds a row with a label). *Timings* longer (`MAX_ENTRIES` 20 → ~60) or a separate list for map lifecycle so a 10× test fits.

### 4.5 PostHog
- For everyone (cheap, a few fields on existing events): `memory_total_mb` (+ `memory_graphics_mb` on Android) on `mission_started`, game end, `missions_map_loaded`, `mission_route_opened`.
- With Extra logging only (like `diag_gps_summary`): `diag_memory_summary` every 5 min of a game (min / max / last of the samples, maps alive, JS heap).
- `app_memory_warning` (level, screen, game status) — for everyone; rare by nature.
- `app_restarted_during_game` — cold start whose rehydrated state is ACTIVE / PAUSED; with what the app did last (camera open flag persisted before launching the picker, last screen). The visible symptom of S6.

### 4.6 Logs
Every snapshot also a `[memory]` log line (logger, so it reaches the same places as `[timing]` / `[gps]`).

## 5. Privacy and cost
Only device / app figures, no location or content. PostHog volume: a few fields on existing events; one summary per 5 min only with Extra logging. Snapshot cost on Android `Debug.getMemoryInfo` is tens of ms — once a minute and at events only, never per frame or per GPS fix.

## 6. Device procedures and pass criteria
Run on a release-like build (`npx expo start --dev-client --no-dev --minify` or a preview build), Android first, then iOS. Read the ⚡ *Memory* section; check one reading against `adb shell dumpsys meminfo <package>`.

| # | Procedure | Pass |
|---|-----------|------|
| T1 | Missions map: list → map → open mission → back, 10× (S3) | `alive` ≤ 1 throughout; total after round 10 within ~20 MB of round 2 (first rounds warm caches) |
| T2 | Route preview: open / close 10× on one mission (S2) | same as T1 |
| T3 | Game 30–60 min with photo, audio and story tasks; samples every minute (S1, S5–S9) | no steady climb after the first ~10 min; after the game ends total drops back near the pre-game value; no pollers / GPS watches left |
| T4 | 5 photo tasks in a row (S6) | peak per photo similar each time, back down after upload; no restart |
| T5 | Two games in a row (S1, S4) | `alive` game map 1, never 2 |
| T6 | Low-end Android (≤ 4 GB RAM) with T3 / T4 | no `app_restarted_during_game` |

A failed row becomes a fix item (e.g. keep the route map alive on the mission screen, smaller decoded images, a different photo path).

## 7. Phases (complexity, no durations)

| Phase | Content | Complexity |
|-------|---------|------------|
| P1 | 4.2 lifecycle for all maps + longer ⚡ list (JS only, works with JS heap now) | LOW |
| P2 | 4.1 native module (Android + iOS) + `utils/memorySnapshot.ts` + memory in lifecycle rows + ⚡ *Memory* section (4.4) | MEDIUM (native code, new dev client) |
| P3 | 4.3 game samples + event snapshots + `[memory]` logs | LOW |
| P4 | 4.5 PostHog fields, `diag_memory_summary`, `app_memory_warning`, `app_restarted_during_game` | MEDIUM |
| P5 | §6 device runs, results into this spec, fix items | — |

Tests: unit tests for the wrapper with a mocked native module (null and real-shaped), ring buffer, lifecycle rows for all three maps, PostHog payloads, restart detection from a rehydrated state. The native code itself is only checked by building and by T1 against `adb`.

## 8. Open questions
1. Low-memory signals (`onTrimMemory` / memory warning) in P2 with the module, or later?
2. `app_restarted_during_game`: worth persisting a "camera open" flag before launching the picker (one AsyncStorage write per photo)?
3. PostHog fields for everyone (§4.5 first bullet) or only with Extra logging?
4. Sentry already samples performance (10 % prod): enough for frame drops / slow screens, or should the ⚡ panel show frame rate too? (Not in this spec.)
5. `expo-av` → `expo-audio` (S7): separate item?

## 9. References
- Spec 005 backlog: item 7 (performance), 10 / 11 (GPS watch leak, diagnostics), 30 / 30b (map instances, the `dumpsys` measurement never run).
- Spec 016 research.md: missions map kept alive, `utils/mapInstances.ts`.
- Spec 015: prefetch (image counts per mission).

## 10. Built (2026-12-02)

Decisions on §8 (defaults taken, change if needed): 1 low-memory signals are in the module (P2); 2 camera flag persisted (two AsyncStorage writes per photo); 3 PostHog memory fields for everyone; 4 frame rate not added; 5 `expo-av` stays a separate item (audit 018 item 28).

| Part | Where |
|------|-------|
| Native module: Android `Debug.MemoryInfo` summary stats + `ActivityManager.MemoryInfo` (free / total RAM, `lowMemory`), `onTrimMemory` (UI hidden skipped) / `onLowMemory`; iOS `phys_footprint`, `os_proc_available_memory`, memory warning notification | `city-alert/modules/app-memory/` (autolinked from `modules/`, checked with `expo-modules-autolinking resolve`) |
| JS binding / reading (null-safe, JS heap fallback), format, PostHog fields, warning listener | `modules/app-memory/index.ts`, `utils/memorySnapshot.ts` |
| Readings of the launch: app start, peak, last 40 labelled, game samples (180) | `utils/memoryLog.ts` |
| Lifecycle for all three maps (created / removed / alive + memory; ready / loaded rows with memory), via `useMapLoadTiming`; ⚡ Timings 20 → 60 rows | `hooks/useMapLoadTiming.ts`, `utils/mapInstances.ts`, `utils/loadTimings.ts` |
| Game samples every 60 s while ACTIVE / PAUSED, readings at mission start / game end, `diag_memory_summary` every 5 samples (Extra logging), `app_memory_warning`, `app_restarted_during_game` | `utils/memoryMonitor.ts`, `hooks/useMemoryMonitoring.ts` (mounted in `app/_layout.tsx`) |
| Camera opened / returned + flag | `utils/launchCamera.ts` (used by `PhotoValidationInput`, `useArchivePhotoCapture`) |
| Readings at photo resized (`utils/imageProcessing.ts`), photo uploaded (`uploadToSignedUrl`), story screen opened (`StoryPage`) | — |
| ⚡ *Memory* section: now / app start / peak / game trend / maps alive (red > 1) / recent 8 / Snapshot; "JS heap only" note on builds without the module | `components/MemoryPanelSection.tsx` in `PerformanceMonitor` |
| PostHog fields on `mission_started`, `mission_route_opened`, `missions_map_loaded`; events documented | `docs/POSTHOG_SETUP.md` |

Not done: "last screen" in `app_restarted_during_game` (would need a write per navigation; the camera flag covers S6); no PostHog game-end event exists, so the game-end reading is local + `diag_memory_summary` only.

Device check first: on Android compare one ⚡ *Now* reading with `adb shell dumpsys meminfo <package>` (TOTAL PSS, Graphics); then T1 / T2.
