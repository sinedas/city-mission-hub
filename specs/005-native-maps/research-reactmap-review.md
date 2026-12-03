# `reactmap` Branch Review — Leaflet → react-native-maps

**Scope**: read-only review of branch `reactmap` (committed + uncommitted work) in `city-alert`.
**Date**: 2026-10-26
**Base used**: `prod` (`90352d4 preview`). `git merge-base HEAD prod` = `prod` tip, and `prod..HEAD` is exactly the 7 map commits. `dev..HEAD` = 12 commits (includes 5 prod-only commits), `master..HEAD` = 495, so neither `dev` nor `master` is the fork point.
**Method**: `git log/diff/show/status`, code reading with line numbers checked by `grep -n`, reading `react-native-maps@1.20.1`, `expo-location` and `@expo/config-plugins` sources in `node_modules`. Static `npx tsc --noEmit -p .` and `npx eslint <files>` were run. Nothing was run on a device, so device behaviour is marked **[UNVERIFIED]**.

---

## 1. Summary

The migration works as designed: both maps sit behind constants, the popup logic is pure and tested (`utils/taskPopupState.ts`, 34 tests), the marker look comes from one source (`utils/markerIcons.ts` + new `NativeTaskMarkerIcon.tsx`), and the `.web.tsx` shims keep web on Leaflet. TS and ESLint show nothing new in the map files.

Before merging, these issues matter most:

1. **GPS watch leak from a race (HIGH).** `NativeMapView` now calls `restartLocationTracking('map_mount')` at the same moment the store calls `startLocationTracking()` (mission start, resume, rehydrate). `services/location.ts` is not re-entrant, so two `watchPositionAsync` subscriptions can be created and one is never removed. GPS then stays on after the game ends.
2. **On iOS, a missing key gives a blank map, not Apple Maps (HIGH).** The docs and `app.config.js` comment say Apple Maps is the fallback. The library code shows otherwise: without the key, Expo does not add the Google Maps pod, and `PROVIDER_GOOGLE` renders `null` with a `console.error`.
3. **The CI change affects every branch (HIGH).** `DEFAULT_PLATFORM: both → android` in `.github/workflows/build-mobile.yml` means pushes to `prod`/`test`/`stage` no longer build iOS.
4. **The Google location layer keeps running while the game is PAUSED (MEDIUM).** `showsUserLocation` is not gated on `isGameActive`, and the map stays mounted while paused. GPS stays on and the store and AsyncStorage are written about once a second, even though `app/index.tsx` stops the expo watch on pause.
5. **Task markers are anchored differently from Leaflet (MEDIUM).** In-game markers use the default `anchor` `{x:0.5,y:1}`. Leaflet centred them, and the route preview uses `{0.5,0.5}`.
6. **The recenter button probably covers the Google logo (MEDIUM, [UNVERIFIED] visually).** Both sit bottom-left. That breaks Google's attribution requirement and the "look for the Google logo" release check.
7. **Perceived slowness.** The strongest likely cause is the test setup: `reactmap` CI builds the `development` profile (dev client, `__DEV__` JS). After that come the native map staying mounted behind every in-game screen and per-fix re-renders of the whole map tree. Store and AsyncStorage writes on every fix happen on `prod` too, so they are not a regression, but they cost the same and now come from two feeds. See §5 for what to measure.

There are also unrelated or side changes mixed into the branch: a task-start accuracy rule change, version bump 1.0.27/136, the CI change, five unused imports in `app/challenge/[id].tsx`, and a `vitest.setup.ts` mock.

**Correction to the caller's brief:** `ios/` and `android/` **still exist locally** (dated Jan 2026, gitignored). `android/app/src/main/AndroidManifest.xml` has no `geo.API_KEY` entry. EAS ignores these folders, but a local `npx expo run:android` would use the stale project and show a grey map.

---

## 2. Inventory

### 2.1 Commits `prod..HEAD`

| Commit | Message | Area | Files |
|---|---|---|---|
| `07a54ac` | initial maps impl | maps, config, docs | `app.config.js` (keys), `app/challenge/[id].tsx` (switch), `NativeRouteMapView.tsx`, `eas.json` (`developmentClient`, `environment`), `package.json` (+`react-native-maps@1.20.1`, `start:dev-client`), lockfile, 2 docs |
| `bc4a4b7` | map implementation 2 | maps, tests | `NativeMapView.tsx`, `TaskMarkerCallout.tsx`, `utils/taskPopupState.ts` + test, `GlobalMapView.tsx` switch, `app/challenge/[id].tsx` (memo `routeTasks` **+ 5 unused imports**) |
| `8b74526` | react map | maps, tests | NativeMapView / Callout iteration, more popup tests |
| `7a40af8` | location migration | location, store, maps, docs | `services/location.ts` (High + `timeInterval`, Balanced first fix), `store/useGameStore.ts` (async `startLocationTracking`, HMR guard, per-fix info + `console.log`), `constants/mapStyle.ts` (**unused**), `location_migration.MD` |
| `1cb56f4` | google maps | maps, **gameplay rule**, i18n, tests | NativeMapView (+190), `TaskStartScreen.tsx` + `utils/gameAnalytics.ts` (**accuracy no longer widens task radius; new `taskStartMaxAccuracy: 30`**), i18n keys, `gameAnalyticsLocation.test.ts` |
| `a1539c8` | reactmap build | **CI, release** | `build-mobile.yml` (`reactmap` trigger → `development` profile; **`DEFAULT_PLATFORM` → android for all branches**), `app.config.js` version 1.0.26/135 → 1.0.27/136 |
| `4fb3541` | vitest | tests | `vitest.setup.ts` global `expo-location` mock (`reverseGeocodeAsync` only) |

### 2.2 Uncommitted (`git status`)

| Status | File | Area |
|---|---|---|
| M | `components/NativeMapView.tsx` | maps — mapType `standard`, `handleRecenterPress` on blue dot, shared marker icon, zIndex |
| M | `components/NativeRouteMapView.tsx` | maps — shared marker icon, `standard` |
| M | `constants/gameDefaults.ts` | config — `outerOutline*`, `darkNotAttemptedEnabled` |
| M | `utils/locationAnalytics.ts` | analytics — outcomes `blue_dot` / `no_location` |
| M | `utils/markerIcons.ts` | maps — `resolveStatusColors()`, Leaflet JS uses `JSON.stringify` of it |
| ?? | `components/NativeMapView.web.tsx`, `components/NativeRouteMapView.web.tsx` | web fallbacks |
| ?? | `components/NativeTaskMarkerIcon.tsx` | maps |
| ?? | `__tests__/unit/utils/markerStatusColors.test.ts` | tests (6) |

### 2.3 Unrelated or side changes mixed in

| Change | Where | Comment |
|---|---|---|
| Task unlock rule: accuracy no longer added to radius, and a poor fix blocks start with an "I'm here" escape | `components/task/TaskStartScreen.tsx:191`, `:229`; `utils/gameAnalytics.ts` | A gameplay change with its own risk. Better as its own PR or commit and changelog entry. |
| CI default platform android for **all** push builds | `.github/workflows/build-mobile.yml:17` | See F-03 |
| `reactmap` push trigger | `build-mobile.yml:26`, `:121-123` | Remove before merge |
| Version bump 1.0.27 / 136 | `app.config.js:1-2` | Needed (runtimeVersion `nativeVersion` protects OTA), but it is a release decision |
| 5 unused imports | `app/challenge/[id].tsx:3-5` (`ScrollView`, `TouchableOpacity`, `Alert`, `Image`, `STYLES`) | Lint warnings, added in `bc4a4b7` |
| `constants/mapStyle.ts` never imported | — | Dead code. NativeMapView sets no `customMapStyle`. |

---

## 3. Findings

Severity applies to release readiness. Complexity: LOW / MEDIUM / HIGH.

| ID | Sev | File:line | Description | Suggested fix | Cx |
|---|---|---|---|---|---|
| F-01 | **HIGH** | `services/location.ts:19,26,31,58`; `components/NativeMapView.tsx:128-131`; `store/useGameStore.ts:234,416,2358,1943,1992` | **Concurrent starts leak a `watchPositionAsync` subscription.** `startContinuousTracking` awaits permission (`:19`), checks `locationSubscription` (`:26`), then awaits `watchPositionAsync` (`:58`) and overwrites the variable. The map-mount effect fires `restartLocationTracking('map_mount')` when `gameStatus` becomes `ACTIVE`, and the map is already mounted from the `/team-name-intro` preload (`GlobalMapView.tsx:73-74`). That is the same tick in which `startGame` (`:234`) or `resumeGame` (`:416`) call `startLocationTracking()`. Rehydrate (`:2358`) has the same race. Both calls pass the null check, so the first subscription is orphaned. `stopContinuousTracking` (`:90-93`) removes only the last one, and the orphan keeps the GPS active until the process dies. | Make start/restart single-flight: keep an in-flight promise in `services/location.ts`, remove any existing subscription *after* the await and before assigning, and re-check. Alternatively drop the `map_mount` restart and rely on the store start. Add a unit test with a mocked `expo-location`. | LOW |
| F-02 | **HIGH** | `app.config.js` iOS `config.googleMapsApiKey` comment; `map_migration.MD` §5 | **On iOS, a missing key gives a blank map, not an Apple Maps fallback.** `@expo/config-plugins/build/ios/Maps.js:55,165` adds the `react-native-google-maps` pod only when the key is set. Without the pod, `react-native-maps/lib/MapView.js:360` resolves `PROVIDER_GOOGLE` to `createNotSupportedComponent`, which logs an error and renders `null`. Verified in library code; device behaviour [UNVERIFIED]. | Correct the comment and doc. Make the build fail when `GOOGLE_MAPS_API_KEY_IOS` / `_ANDROID` is missing for non-development profiles (throw in `app.config.js` when `EXPO_PUBLIC_ENV` is `staging`/`production`). | LOW |
| F-03 | **HIGH** | `.github/workflows/build-mobile.yml:17` | `DEFAULT_PLATFORM` changed from `both` to `android` globally, so `prod`/`test`/`stage` push builds now skip iOS. The comment at `:5` says reactmap builds "APK + iOS", which contradicts this. | Restore `both`, or pick the platform per branch. Drop the `reactmap` trigger before merge. | LOW |
| F-04 | MEDIUM | `components/NativeMapView.tsx:453-454`; `components/GlobalMapView.tsx:74`; `app/index.tsx:375-387` | **Location layer stays on while PAUSED.** The map stays mounted while PAUSED, and `showsUserLocation={!!checkLocation}` ignores game state. `app/index.tsx` stops the expo watch on pause, but Google keeps GPS on and `handleUserLocationChange` → `updateLocationFromGPS` keeps writing the store and AsyncStorage. Leaflet had no GPS of its own, so this is a regression. The same applies during the `/team-name-intro` preload. | Gate `showsUserLocation` and `onUserLocationChange` on `isGameActive` (prop already present). Consider `updateLocationFromGPS` ignoring fixes when `gameStatus !== 'ACTIVE'`. | LOW |
| F-05 | MEDIUM | `components/NativeMapView.tsx:381-393` | **Task-marker anchor.** No `anchor`, so the default `{x:0.5,y:1}` applies (`MapMarker.d.ts` `@default`). The 44px box's bottom edge sits on the coordinate, so the glyph is drawn about 22px north of the task. Leaflet uses `iconAnchor: [touch/2, touch/2]` (`utils/markerIcons.ts:199-200`), and the route preview uses `{0.5,0.5}` (`NativeRouteMapView.tsx:115`). This also shifts the London coach-mark target (map centre). | Add `anchor={{ x: 0.5, y: 0.5 }}` to in-game task markers. | LOW |
| F-06 | MEDIUM | `components/NativeMapView.tsx:506-515`, `:552-556` | The recenter button is at bottom-left (10,10), which is where Google draws its logo by default. Google requires the logo to stay visible, and the iOS release check depends on seeing it. [UNVERIFIED] visual overlap. | Use `mapPadding={{ bottom: 56 }}` (or `left`) to move the logo, or move the button. | LOW |
| F-07 | MEDIUM | `store/useGameStore.ts:2016-2023`, `:2094` | **The restart window hides the stop.** `restartLocationTracking` sets `isTrackingLocation:false` before awaiting. If the game ends or pauses in that window, `stopLocationTracking` returns early on its guard (`:2094`). The restart then completes and sets `isTrackingLocation: ok`, leaving an active watch after the game ended. The status is not re-checked after the await. | After the await, re-check `gameStatus === 'ACTIVE'` and stop if not. Make the stop guard use `isContinuousTrackingActive()`. | LOW |
| F-08 | MEDIUM | `components/NativeMapView.tsx:486-498` | **The player ring is a custom Marker with `tracksViewChanges` settling to false.** `location_migration.MD` trap #1 says exactly this pattern "often froze position" on Android. The comment at `:480-485` claims it is safe because only the coordinate changes. The ring follows the throttled store fix, while Google's dot follows the unthrottled feed, so they can differ by one tick or by source (expo vs Google). [UNVERIFIED] on device. | Verify on Android over a 10-min walk. If it freezes, keep `tracksViewChanges` true for this one static view (cheap: one small view), or drop the ring. | LOW |
| F-09 | MEDIUM | `components/NativeMapView.tsx:139-160` | `onUserLocationChange` data is taken unchecked. The payload carries `timestamp` and `isFromMockProvider` (Android `MapView.java:268-280`) and iOS `horizontalAccuracy` can be `-1` (`AIRGoogleMap.m:886`). The handler drops the timestamp, so the cached first fix from `getLastLocation()` (`FusedLocationSource.java` `activate`) can be stored as fresh. `accuracy: -1` passes `<= 20` and becomes `lastKnownGoodLocation`. `?? 0` likewise treats a missing accuracy as perfect. | Ignore fixes with `accuracy < 0` or a timestamp older than about 10 s. Optionally log `isFromMockProvider`. | LOW |
| F-10 | MEDIUM | `components/NativeMapView.tsx:441-463` | The Google layer's request rate is left to native defaults (Android `FusedLocationSource`: HIGH_ACCURACY, 5000 ms interval). Fused shares fixes across requests, so with the expo watch at 900 ms both feeds arrive at about 1 Hz [UNVERIFIED rate]. Two sources feed one throttled store, so accepted fixes may alternate between providers. | Pick one live feed per screen: either set `userLocationUpdateInterval`/`userLocationPriority` and stop the expo watch while the map is visible, or turn `showsUserLocation` off and draw from the store. `location_migration.MD` lists this as an open option. | MEDIUM |
| F-11 | LOW | `components/NativeMapView.tsx:459-461`, `:57-58`, `:481`; `GlobalMapView.tsx:24-28`; `NativeMapView.tsx:1-11` | Stale comments: the `mapType` comment describes satellite/hybrid and says `standard` was rejected; the ring comments mention hybrid imagery; the GlobalMapView header says the native map is "read-only, buttons do nothing"; the file header says "iteration 1". The `:231` comment "Geo missions: follow the GPS fix" is only true while `mapCenter` is null. | Update the comments. | LOW |
| F-12 | LOW | `components/NativeMapView.tsx:326` | Recenter fallback prefers `lastKnownGoodLocation` over `lastKnownLocation`, which is the stale-accurate pattern trap #2 warns about. `gps_age_ms` (`:327-329`) measures store age, not blue-dot age, so the new `blue_dot` analytics are labelled with the wrong age. | Use `lastKnownLocation ?? lastKnownGoodLocation`. Record the blue-dot timestamp in `blueDotRef`. | LOW |
| F-13 | LOW | `components/NativeMapView.tsx:344-351`, `:360-364` | `openAnyTask` (`GAME_MODE.openAnyTask`, `__DEV__` only, `constants/gameDefaults.ts:63`) is not passed to `resolvePopupAction`. Leaflet honoured it (`mapTemplate.ts:506`). Dev-only gap. | Add `openAnyTask: GAME_MODE.openAnyTask` to the context. | LOW |
| F-14 | LOW | `components/NativeRouteMapView.tsx:113-117` | Read-only preview markers keep Google's default `moveOnMarkerPress`, so a tap pans the preview. Framing (`fitToCoordinates`) runs only on `onMapReady`, so if `tasks` changes afterwards the preview is not reframed. | Set `moveOnMarkerPress={false}` on MapView. Reframe in an effect on `framePoints`. | LOW |
| F-15 | LOW | `components/GlobalMapView.tsx:153` | `lastKnownLocation ?? lastKnownGoodLocation` is now also passed to `WebMapView`, so the rollback path (`USE_NATIVE_MAP=false`) is no longer the same as `prod` (`prod` passed good-first). | Accept and document it, or choose per renderer. | LOW |
| F-16 | LOW | `services/location.ts:41`, `:136` | `maxAge` is not a `getCurrentPositionAsync` option (tsc TS2353), so it is silently ignored. This existed on `prod` already, but the new comments rely on it. | Use `getLastKnownPositionAsync({maxAge})` first, or remove it. | LOW |
| F-17 | LOW | `components/NativeMapView.tsx:519-538` | The sheet has no Android back-button handling (back navigates instead of closing) and no safe-area bottom inset (`paddingBottom: 28` fixed). [UNVERIFIED] on notched iOS and gesture-nav Android. | `BackHandler` while `selectedTaskId`; add `useSafeAreaInsets().bottom`. | LOW |
| F-18 | LOW | `app/challenge/[id].tsx:3-5`; `constants/mapStyle.ts` | Unused imports and an unused module. | Remove them. | LOW |
| F-19 | LOW | `docs/ai/agent-work-files/native-maps-migration-plan.md` | Stale details: commit `323b8a8` (branch was rebased), "TS clean" (see §7), `MapFirstTimeTooltip.tsx` "likely wrong". The native button sits at the same 10/10/40 spot as the Leaflet one, so `paddingBottom: 80` (`MapFirstTimeTooltip.tsx:170`) probably still fits, but its comment mentions the WebView. | Update the doc. | LOW |

Checked and not a bug: `initialCamera` recomputing on `center` change is harmless because Android only applies it once (`MapView.java:546-551` `initialCameraSet`). The `zoomIsFixed` semantics match Leaflet (`WebMapView.tsx:147-149`). `markerVisualKey` and `taskMarkers` memoisation are correct, and lint finds no `exhaustive-deps` issues in the map files. Every `setTimeout` in the map effects is cleared in cleanup.

---

## 4. Leaflet parity matrix

"Leaflet" means `components/WebMapView.tsx` + `utils/mapTemplate.ts` on `prod`.

| Feature | Leaflet | Native | Status |
|---|---|---|---|
| Task markers, 5 status colours + dead_zone colour | `addTaskMarkers`, `STATUS_COLORS` | `NativeTaskMarkerIcon` via `getStatusColor` | Parity (colours shared; dark not-attempted applies to both) |
| Virtual mission "next task yellow" | 5 inline copies | `resolveIconStatus` | Parity. Leaflet also falls back to the first task when `nextTaskToOpen` is null (`WebMapView.tsx:256-263`); native colours only `nextTaskToOpen`, but `app/index.tsx` auto-sets it. |
| Marker anchor | centred (`markerIcons.ts:199-200`) | bottom-centre default | **Gap — F-05** |
| Popup: name, points (hidden for wordle/roulette/bomb), status, distance | HTML popup | bottom sheet `TaskMarkerCallout` | Parity (layout differs on purpose) |
| Popup buttons: Open task / Inventory (reward) / disabled Dead zone | `mapTemplate.ts:583-596` | `resolvePopupAction` + sheet | Parity |
| `openAnyTask` dev override | yes | no | Gap (dev only) — F-13 |
| Reward press → `emitRewardPress` | `rewardPress` message | `onRewardPress` | Parity |
| Live distance update in open popup | `updateUserLocation` DOM patch | re-render via `userLocation` prop | Parity |
| Boundary circle, hidden when not ACTIVE | `updateCircle`/`removeCircle` | `<Circle>` gated by `showAlertCircle` | Parity |
| Mission centre dot | yes | `<Marker>` centreDot | Parity |
| Player dot | own 20px blue divIcon, throttled injection | Google My Location + white ring | Different by design. Accuracy halo is new. See F-08. |
| Recenter button (geo) | fresh high-accuracy fix (`refreshLocationNow`), then centre at z16 | centre on blue dot at z16, no fresh fix | Changed by design (uncommitted). Store no longer gets a forced fix on tap. |
| Recenter button (virtual) | `centerOnCurrentMission` | centre on next or first task | Parity |
| Zoom +/- control | `L.control.zoom` bottom-right | none (pinch only) | **Gap** — decide whether it is needed |
| `zoom_is_fixed` flag | read once per mount | read once per mount | Parity |
| Camera follows `center` (mapCenter / derived) | `setView` on change | `animateCamera` on change | Parity |
| `mapVisualReady` for London coach marks | `moveend` or 750 ms | 350+50 ms timer or 750 ms fallback | Weaker signal (no completion callback). Coach marks not confirmed on device [UNVERIFIED]. |
| `notifyMapTaskIconPressed` (coach) | on Open-task press | on Open-task press | Parity |
| Archive photos button, menu, points, timer overlays | GlobalMapView overlays | same overlays | Parity (renderer-independent) |
| Tile provider switch (`tileProvider` osm/mapbox/maptiler) | `mapTemplate.ts:271-303` | ignored (Google only) | Gap by design. `tileProvider` is still persisted (`useGameStore.ts` partialize) and is now dead state for native. |
| Loading spinner | `#loading` overlay | none | Minor gap |
| Attribution | OSM | Google logo (must stay visible) | See F-06 |
| Heading cone, smooth dot animation | **not present** (searched `mapTemplate.ts`, `WebMapView.tsx`) | not present | N/A — not a parity gap |
| Dead-zone visuals | status colour + disabled button only | same | Parity (no extra overlay in Leaflet) |
| Route preview: framed route, centre dot, boundary, read-only | `fitBounds` padding 40 | `fitToCoordinates` padding 60, `onPress` undefined | Parity. Taps still pan the camera — F-14. |
| Web platform | Leaflet | `.web.tsx` re-exports Leaflet | Parity |

---

## 5. Performance

### 5.1 What runs on every accepted GPS fix

`updateLocationFromGPS` (`store/useGameStore.ts:2107-2155`) is throttled to `locationUpdateThrottle: 900` ms (`constants/gameDefaults.ts:172`, set on `prod` in `50eff18`, **not** on this branch). Each accepted fix:

1. `set({lastKnownLocation, lastKnownGoodLocation, _lastLocationUpdateTime})`. Zustand runs every subscriber's selector.
2. **The persist middleware serialises the whole partialized state** (`:2234-2283`): task statuses, answers, transformed images, `challengeData` and the current mission's full `cachedTasks`. It then writes `game-store` to AsyncStorage. `lastKnownLocation` is itself persisted, so the write is not redundant, but it happens about once a second during play. This happens on `prod` too.
3. Re-renders in subscribers:
   - `components/GlobalMapView.tsx:62-63` → `NativeMapView` (not `memo`) → `MapView` + `Circle` + centre `Marker` + ring `Marker` reconcile. Task markers are skipped thanks to the `useMemo` at `:378-407`. `TimerDisplay` and `LondonMapCoachHost` are not memoised.
   - `app/index.tsx:67-68`: the whole home screen re-renders. This happens on `prod` too.
   - `app/task/[id].tsx:82-83`, `components/task/TaskStartScreen.tsx:96-115`, `app/challenge/[id].tsx:105`, `app/circle-intro.tsx:30-31`, `app/challenges/index.tsx:56-57`, `components/archive/ArchivePhotoAlbum.tsx:185` when those screens are mounted.
4. Logging: `log.info(gpsLine)` (GameStore is INFO outside production, `config/loggerConfig.ts:16`) **plus** an unconditional `console.log` in `__DEV__` (`:2141-2145`, new on this branch). The size-logging storage wrapper also logs every persist write in `__DEV__` (`utils/gameStatePersistence.ts:103-118`).

Rates: on Android the expo watch rate is about the same as on `prod`. `prod` used `Highest` (expo default interval 1000 ms); the branch uses `High` + `timeInterval: 900` (`expo-location LocationHelpers.kt:134-138`, `services/location.ts:58-63`). The new input is Google's `onUserLocationChange`: Android requests a 5000 ms interval, but Fused can deliver at the shared faster rate. iOS fires on every `myLocation` KVO change [UNVERIFIED rate]. Each event crosses to JS, but the throttle drops most of them, so the **accepted** set rate stays close to `prod` (about 1 Hz).

### 5.2 Ranked likely contributors to "feels slower"

The list ranks likelihood using code evidence; none of it is measured yet.

| # | Contributor | Evidence | Regression vs `prod`? |
|---|---|---|---|
| 1 | **Comparing different build types.** `reactmap` CI builds the `development` profile (`build-mobile.yml:121-123`, `eas.json` `developmentClient: true`). Dev-client JS runs unminified with `__DEV__` checks, dev logging and (with Metro) a debug bundle. | config | Test-setup artefact |
| 2 | **The native Google map stays mounted, at opacity 0, behind every in-game screen**, including task, camera, PAUSED and `/team-name-intro` preload (`GlobalMapView.tsx:73-76`, `:132-137`), with the My Location layer active (F-04). A GL map view keeps rendering and tracking location; a hidden WebView likely did less work [UNVERIFIED]. The migration plan already marks this as an open high-risk item. | code | Likely yes |
| 3 | **Per-fix React work now sits in the JS tree of a native view.** With Leaflet, a fix became one throttled `injectJavaScript` string (`WebMapView.tsx:217-231`). Now `GlobalMapView` → `NativeMapView` → `MapView` children reconcile about every second, and on Fabric the changed marker coordinate is committed. This is moderate on its own, but it adds to #4. | code | Yes (new cost) |
| 4 | **Persist plus multi-screen re-renders on every fix** (§5.1 items 2–3). The cost scales with mission size (`cachedTasks`, answers). | code | No (already on `prod`), but now fed by two sources |
| 5 | **`tracksViewChanges` windows**: on mount and on every marker visual change, all task markers plus the centre dot are re-snapshotted for 750 ms (`NativeMapView.tsx:210-214`). With 20+ SVG markers this is a UI-thread spike after each task status change. | code | Yes (Android-specific) |
| 6 | **Leaked GPS watches** (F-01): extra native location callbacks and GPS power that grow with mission start/resume cycles. | code | Yes |
| 7 | Dev logging per fix (`console.log` + `log.info` + persist size log). Dev and staging only. | code | Partly (the `console.log` is new) |

Positive changes: `mapType="standard"` instead of hybrid means lighter tiles, and `routeTasks` memoisation (`app/challenge/[id].tsx`) avoids re-arming the preview snapshot.

### 5.3 What to measure to confirm

1. **Same build type:** build `staging` (release JS) from `reactmap` and from `prod`, and compare on the same device and route. With `USE_NATIVE_MAP=false` on the branch build you can isolate the map from the location and store changes.
2. **Hidden-map cost:** on a task screen, `adb shell dumpsys gfxinfo eu.cityalert.app.staging` (janky frames) and a Perfetto or Android Studio CPU/GPU trace, with the map mounted vs temporarily unmounted when `!isVisible`.
3. **GPS feeds:** count `onUserLocationChange` events/s vs accepted `updateLocationFromGPS` calls/s (temporary counters, or the existing `trackGPSUpdate`/`trackZustandUpdate` with `PERFORMANCE_SETTINGS.metricsEnabled`).
4. **Leaked watches:** `adb shell dumpsys location` after start → pause → resume → end. Active requests from the app should drop to 0 after the game ends.
5. **Persist cost:** the `Saved game-store: N KB` dev log gives size per write; time `JSON.stringify(partialize(state))` once for the largest mission.
6. **Re-render counts:** `trackComponentRender('NativeMapView')` runs only on mount (`NativeMapView.tsx:180-182`). Use the React DevTools Profiler, or a per-render counter, on `GlobalMapView`, `NativeMapView` and `IndexScreen` over 60 s of walking.
7. **Snapshot spikes:** a Perfetto trace around a task completion, to see the 750 ms re-track window.

---

## 6. Security and configuration

| Item | Finding |
|---|---|
| Key wiring | `app.config.js` reads `process.env.GOOGLE_MAPS_API_KEY_IOS` (`ios.config.googleMapsApiKey`) and `GOOGLE_MAPS_API_KEY_ANDROID` (`android.config.googleMaps.apiKey`). No literal key in the changed source files (code reading). |
| Key scan | An automated pattern scan of tracked and changed files **could not be run (tool permission denied)**. Reading `.env` was also denied. **[UNVERIFIED]**: that `.env` (tracked in git despite `.gitignore:34`, see `map_migration.MD` §4) contains no Maps key. Run a secret scan (e.g. `gitleaks`) before merge. |
| Key restrictions | `map_migration.MD` "Outstanding": key **unrestricted**. The Android SHA-1 pairs (incl. development) and the iOS bundle IDs are not applied. Required before staging or production. |
| Key exposure | Mobile Maps keys are embedded in `AndroidManifest.xml` and the iOS AppDelegate (`@expo/config-plugins ios/Maps.js:98-99`), so restrictions are the only protection. Enable only Maps SDK for Android/iOS on the key. |
| EAS env | `eas.json` profiles set `environment` (`development`/`preview`/`production`). The doc uses the legacy `eas secret:create`. Whether project secrets reach these environments is **[UNVERIFIED]**; check with `eas env:list --environment <env>`. |
| Missing-key behaviour | Android: grey map. iOS: **blank map** (F-02), not Apple Maps. |
| Other values in config | `eas.json` holds the public OAuth client ID and PostHog project keys. These are public client identifiers, unchanged by this branch, and not Maps keys. |
| Stale native folders | Local `ios/`, `android/` exist (Jan 2026) without the Maps key. They are gitignored, so EAS is unaffected; local `expo run:*` needs `npx expo prebuild --clean`. |
| Mock locations | `isFromMockProvider` is available in the Google event but not used (F-09). It was not checked on `prod` either. |

---

## 7. Tests

### 7.1 What exists for the new code

| Test | Covers | Count |
|---|---|---|
| `__tests__/unit/utils/taskPopupState.test.ts` | icon status, reward detection, popup action order, points visibility, distance and format, range, callout press routing | 34 |
| `__tests__/unit/utils/markerStatusColors.test.ts` (new) | `darkNotAttemptedEnabled` for `getStatusColor` and `generateMarkerIconsJS` | 6 (2 `test.each`) |
| `__tests__/unit/utils/gameAnalyticsLocation.test.ts` | new accuracy-precondition rule via `buildTaskDistanceProps` | 10 |
| `__tests__/unit/utils/mapEvents.test.ts` | pub/sub (existing) | — |

The new test's assertions match the code. `generateMarkerIconsJS` contains `#6b7280` and `#9ca3af` only through `resolveStatusColors()` (`utils/markerIcons.ts:31,40`), so the `not.toContain` checks are sound.

### 7.2 Gaps (project rules require unit + integration + e2e)

| Gap | Type | Suggested test |
|---|---|---|
| `services/location.ts` start/restart/stop, including concurrency (F-01) | unit | mock `expo-location`, call start twice concurrently, assert one live subscription and that stop removes all |
| `startLocationTracking` / `restartLocationTracking` HMR guard, stop-during-restart (F-07) | integration (store) | real store, mocked service |
| `NativeMapView` behaviour: recenter outcomes (`blue_dot`/`no_location`), marker press → sheet → action, `showsUserLocation` gating | unit (component) | `vi.mock('react-native-maps')` with stub components; currently none |
| `NativeTaskMarkerIcon` outline toggle | unit | render with `outerOutlineEnabled` true/false |
| `.web.tsx` shims export the Leaflet components | unit | import and compare identity |
| `handleUserLocationChange` input validation (F-09) | unit | once implemented |
| End-to-end map journey (start mission → marker → open task → back → recenter) | e2e | none exists; `__tests__/e2e/` has only restart journey and storybook. Native maps cannot run in Vitest/jsdom, so a device e2e (Maestro/Detox) or a documented manual script is needed. |

### 7.3 Existing tests likely affected

| Test | Issue |
|---|---|
| `__tests__/unit/components/task/TaskStartScreen.test.tsx:159-171`, `:203-216`, `:249-261` | Self-contained arithmetic tests that still encode the **old** rule (`distance <= threshold + accuracy`, local `TASK_START_ACCURACY_THRESHOLD = 30`). They will pass, but they now describe behaviour the code no longer has. Rewrite them against the component or `LOCATION_CHECK_DEFAULTS.taskStartMaxAccuracy`. |
| Tests reaching `startLocationTracking` without their own `expo-location` mock | The global mock (`vitest.setup.ts:101-105`) provides only `reverseGeocodeAsync`. `startLocationTracking` would now log `Failed to start GPS watch` (caught at `useGameStore.ts:1986-1988`), which breaks the pristine-output rule. Current tests stub `startLocationTracking` (`gameStatePersistence.test.ts:133+`) or `startGame` (`missionRestartJourney.test.ts:39`), so the risk is low today. |
| `markerStatusColors.test.ts` | Mutates the shared `MARKER_CONFIGURATION` and restores it in `afterEach`. Safe under Vitest per-file isolation. |

Tests were read, not run.

### 7.4 Static checks run

- `npx tsc --noEmit -p .`: **107 errors in 27 files**, none in `NativeMapView*`, `NativeRouteMapView*`, `NativeTaskMarkerIcon`, `GlobalMapView`, `TaskMarkerCallout`, `markerIcons`, `taskPopupState`, `locationAnalytics`. Errors in branch-touched files sit outside the branch hunks:
  - `store/useGameStore.ts` (10, at lines 542–2351)
  - `services/location.ts:41,136` (`maxAge`, already on `prod`)
  - `vitest.setup.ts:9` (`__DEV__`, not in the branch hunk)
  - `services/dataSync.ts:215` `DEV_USE_BUNDLED_MISSION_LIST`: **confirmed not from this branch.** `dataSync.ts` is unchanged vs `prod`, and the export is commented out on `prod` too (`constants/gameDefaults.ts:8`). At runtime the destructured value is `undefined`, so it is harmless.

  The migration plan's "TS clean" claim does not hold for the whole project today.
- `npx eslint` on 21 branch-touched files: **0 errors, 26 warnings**. Five of them are the branch's unused imports in `app/challenge/[id].tsx`; the rest are pre-existing `require()` / array-type warnings.

---

## 8. Release checklist

| # | Item | Status | Cx |
|---|---|---|---|
| 1 | Fix F-01 (watch race) and F-07 (stop during restart) | open | LOW |
| 2 | Gate the location layer on `isGameActive` (F-04) | open | LOW |
| 3 | Marker anchor (F-05), Google logo visible (F-06) | open | LOW |
| 4 | Restore `DEFAULT_PLATFORM: both`, remove the `reactmap` trigger (F-03) | open | LOW |
| 5 | Google Cloud: two restricted keys (Android: 3 package+SHA-1 pairs incl. development; iOS: 2 bundle IDs), Maps SDK Android/iOS only | open (`map_migration.MD` Outstanding) | LOW |
| 6 | EAS: `GOOGLE_MAPS_API_KEY_*` present in `development`, `preview`, `production` environments (`eas env:list`) | [UNVERIFIED] | LOW |
| 7 | Fail the build when a Maps key is missing for staging/production (F-02) | open | LOW |
| 8 | iOS: build and check on a device that the map renders **with the Google logo**; check `onUserLocationChange` rate and payload; check new architecture (`newArchEnabled: true`) + Google provider | never done (plan "iOS untested") | MEDIUM |
| 9 | Android release build (`staging`) on a device: markers paint, ring does not freeze (F-08), London coach marks appear, battery over a long game, hidden-map cost (§5.3) | open | MEDIUM |
| 10 | Web: `npx expo export -p web` (static) renders map screens via the `.web.tsx` shims | [UNVERIFIED] — not run | LOW |
| 11 | Decide the switches: keep `USE_NATIVE_MAP` / `USE_NATIVE_ROUTE_MAP = true` for release; the rollback is a code change plus a new build (not OTA-safe across runtimeVersion) | decision | LOW |
| 12 | OTA safety: keep the version bump (1.0.27/136). With `runtimeVersion.policy: nativeVersion` (`app.config.js:162-164`), do **not** publish this JS as an update to the 1.0.26 runtime, which lacks the native module | keep | LOW |
| 13 | Split or flag the unrelated task-start accuracy rule change; add a changelog entry | open | LOW |
| 14 | Clean-up: unused imports, `constants/mapStyle.ts`, stale comments (F-11), dead Leaflet code per plan (after native is proven) | open | LOW |
| 15 | Tests per §7.2, including a device e2e or a documented manual map script | open | MEDIUM |
| 16 | Docs: update `.ai_project_memory/constitution-frontend.md` (§1.1 mobile stack has no maps row; §1.2 lists Leaflet only for web) and `architecture.md` (react-native-maps + Google Maps SDK as an integration, key handling), `city-alert/docs/DOCUMENTATION.md:312`, the migration plan's stale facts (F-19), `map_migration.MD` iOS fallback text (F-02), `CHANGELOG.md` | open | LOW |
| 17 | Tutorial screenshots still show Leaflet (`components/tutorial/`) | open (from plan) | LOW |
| 18 | Locally: `npx expo prebuild --clean` before any `expo run:*` (stale `ios/`, `android/` present) | note | LOW |
| 19 | Secret scan of the repo and the tracked `.env` before merge (could not be done in this review) | open | LOW |

---

## Verification commands used (reproducible)

```bash
git merge-base HEAD prod; git rev-list --count prod..HEAD    # base = prod, 7 commits
git diff prod -- <file>; git show <commit> --stat
grep -n "<symbol>" <file>                                     # every file:line above
grep -n "anchor" node_modules/react-native-maps/lib/MapMarker.d.ts
sed -n 350,365p node_modules/react-native-maps/lib/MapView.js # iOS google → not-supported
grep -n "useGoogleMaps\|apiKey" node_modules/@expo/config-plugins/build/ios/Maps.js
sed -n 130,140p node_modules/expo-location/android/src/main/java/expo/modules/location/LocationHelpers.kt
npx tsc --noEmit -p .
npx eslint <21 branch files>
```
