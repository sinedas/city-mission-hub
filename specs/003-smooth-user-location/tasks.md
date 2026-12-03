# Tasks: Smooth User Location on the Mission Map

**Input**: Design documents from `city-mission-hub/specs/003-smooth-user-location/` (spec.md, plan.md, research.md, data-model.md, contracts/webview-user-location.md, quickstart.md)
**Prerequisites**: plan.md (required), spec.md (required)

## Format: `- [ ] [ID] [STREAM] [P?] [Story?] Description {traceability}`
- **[STREAM]**: work stream from plan.md: `[UI]` mobile map, `[INT]` RN ↔ WebView contract/orchestration, `[TEST]` tests and fixtures, `[DB]` store data shape (client-side only)
- **[P]**: can run in parallel (different file, no dependency on an incomplete task)
- **[USn]**: user-story increment (see below). Setup, Foundational and Polish tasks carry no story label
- Repo root for code: `/Users/dslavec1/citiy-alert-project/city-alert` (all code paths below are relative to it)
- **Tests are written, not executed, by the implementer.** The user runs them (project convention). Every test task must leave the suite runnable with pristine output.

## User-story increments

The spec has one primary user story. Its workflow is split into three increments that can each be shipped and tested on their own:

| Story | Increment | Spec coverage |
|-------|-----------|---------------|
| **US1** (P1, MVP) | Smooth, steady dot: glide, smoothing, snap, no dropped fix, accuracy circle, gameplay untouched, no follow | FR-001–FR-008, FR-015, FR-016; TC-1–TC-7, TC-16–TC-18; NFR-001, NFR-003 |
| **US2** (P2) | Direction cone: compass when standing, GPS course when walking | FR-009–FR-011, FR-010a; TC-8–TC-11 |
| **US3** (P3) | Lifecycle and stale: hidden map, pause, background, return to map, grey dot | FR-012–FR-014; TC-12–TC-15 |

In US1 and US2 the controller is "live" whenever the mission uses location (same as today's behaviour). US3 adds the visibility/AppState gating.

## Path Conventions
- `utils/` pure modules and WebView JS generators; `hooks/` React wiring; `services/location.ts` Expo location wrappers
- `__tests__/unit/…`, `__tests__/integration/…`, `__tests__/e2e/…`, fixtures in `__tests__/fixtures/userLocation/`

## Approvals recorded (CLAUDE.md "Ask first")
- 2026-10-19: owner approved (a) additive `heading` / `speed` / `timestamp` fields on store location objects (research R4), and (b) extracting `buildMapHtml()` from `WebMapView` (research R9).

---

## Phase 1: Setup

- [X] T001 [INT] **Implementation-conflict check**: in `city-alert/`, excluding `node_modules`, grep for `updateUserLocation`, `userLocationMarker`, `user-location` and `generateJavaScript(`. Confirm:
  - the only callers are `utils/mapTemplate.ts` and `components/WebMapView.tsx` (lines 247, 548);
  - `components/RouteMapView.tsx` calls `generateJavaScript` with `previewMode: true`;
  - `.storybook/` does not reference these functions.

  Note any extra caller in this task line before continuing. {plan "Implementation Conflicts"}

  **Result (2026-10-19)**:
  - Code callers are only `utils/mapTemplate.ts` and `components/WebMapView.tsx:248,548`.
  - `RouteMapView.tsx:54` uses `{ previewMode: true }`. No `.storybook/` references.
  - `generateUserLocationMarker` has no caller.
  - Other mentions are only in historical docs (`plans/*.md`, `docs/ai/agent-work-files/route-preview-map-plan.md`), which stay unchanged.
  - **Extra conflict**: `__tests__/unit/utils/mapTemplatePreviewMode.test.ts:85-93` asserts the initial dot at the map centre ("still places the user location marker at init…") and the "Non-geo mission: skip initial user location marker" comment. Both are intentionally changed by 003-IMPL-03 and are updated in T017.
- [X] T002 [UI] Extract the HTML document assembly from the `htmlContent` `useMemo` in `components/WebMapView.tsx` (lines 368-484) into an exported pure function `buildMapHtml(params)` in `utils/mapTemplate.ts`.
  - `params`: `initialCenter`, `alertCircleCenter`, `nextTaskToOpen`, `checkLocation`, `openAnyTask`, `t`.
  - The output must be byte-for-byte the same as today. `WebMapView` calls `buildMapHtml` inside the same `useMemo` with the same dependencies and keeps the existing eslint-disable comment and its explanation.

  {research R9, approval (b)}
- [X] T003 [TEST] **E2E feasibility spike**: create `__tests__/e2e/mapUserLocation.test.ts`.
  - Header and opt-in: `// @vitest-environment node`, opt-in via `RUN_MAP_E2E_TESTS === 'true'` using `describe.skipIf`, with a header comment mirroring `__tests__/e2e/storybookScreenshot.test.ts`.
  - `vi.mock('../../store/useGameStore', …)` returning `{ getState: () => ({ tileProvider: 'osm' }) }`, as in `__tests__/unit/utils/mapTemplatePreviewMode.test.ts`.
  - Launch `chromium` from `playwright` and `page.route('**/*', …)`: abort every request except `unpkg.com`, which blocks tiles.
  - `page.addInitScript`: stub `window.ReactNativeWebView = { postMessage() {} }`.
  - `page.setContent(buildMapHtml({...geo mission params...}), { waitUntil: 'load' })`.
  - Assert `await page.waitForFunction(() => window.mapInitialized === true && !!window.map)`.
  - Close the browser in `afterAll`.

  {research R9}
- [X] T004 [TEST] **GATE: the user runs T003** — **PASSED 2026-10-20** (run on request: Leaflet from unpkg initialised in Playwright Chromium, 1 test, 1.75 s). E2E work may continue. (`RUN_MAP_E2E_TESTS=true npx vitest run __tests__/e2e/mapUserLocation.test.ts`). Record the result on this line.
  - If it fails, stop E2E work (T023, T030, T037) and revisit research R9 with the user.
  - Non-E2E tasks may continue.

  {plan Phase 2 step 0}
- [X] T005 [UI] Add `export const USER_LOCATION_DISPLAY` to `constants/gameDefaults.ts`, next to `WEBVIEW_DEFAULTS`. Give every value a short "why" comment and state that the final values come from the field test (spec §5):

  | Group | Keys and values |
  |-------|-----------------|
  | Glide, snap, stale | `glideMs: 1000`, `snapDistanceM: 50`, `snapGapMs: 10000`, `staleMs: 30000`, `minMoveM: 1.0` (raised from 0.5 during T012, see research R3) |
  | Smoothing | `minAccuracyM: 3`, `movingSpeedMps: 0.5`, `qStationary: 0.5`, `qMoving: 4`, `qUnknown: 9` |
  | Heading source | `walkingSpeedEnterMps: 1.0`, `walkingSpeedExitMps: 0.7` |
  | Heading gate | `headingSmoothingAlpha: 0.3`, `headingMinIntervalMs: 250`, `headingMinDeltaDeg: 5` |
  | Cone | `coneWidthDeg: { course: 35, 3: 35, 2: 60, 1: 120, 0: 180 }`, `coneLengthPx: 36`, `coneRotateTransitionMs: 250` |

  {research R3, R5, R7}
- [X] T006 [TEST] [P] Create deterministic fixture sequences in `__tests__/fixtures/userLocation/`:
  - Files: `standing-scatter.json`, `straight-walk.json`, `junction-turn.json`, `building-gap.json`, `large-jump.json`.
  - Format: an array of `{ latitude, longitude, accuracy, heading, speed, timestamp }`, spaced 2000 ms apart, with a fixed base point in an old town.
  - `standing-scatter`: 60 fixes, seeded scatter up to 15 m, accuracy 8–20, speed 0–0.3, heading -1.
  - `straight-walk`: 1.4 m/s due east, ±6 m noise, speed ~1.4, heading ~90.
  - `junction-turn`: walk, then a 20 s stop, then walk north.
  - `building-gap`: a 40 s gap.
  - `large-jump`: a 120 m jump.
  - Add `__tests__/fixtures/userLocation/README.md` describing the generator parameters and seed, and that the files are synthetic and may later be replaced by real field recordings.

  {plan DoD "recorded position sequences"}

## Phase 2: Foundational (blocking prerequisites)

- [X] T007 [INT] [P] Create `utils/throttleLatest.ts`: `createThrottleLatest<T>({ intervalMs, onEmit, now?, setTimer?, clearTimer? })`, returning `{ push(value), flush(), cancel() }`.
  - If the window is open, emit immediately.
  - Otherwise keep the newest value as pending and emit it once at `lastEmit + intervalMs`.
  - `flush()` emits the pending value now. `cancel()` drops the pending value and its timer.
  - Inject `now`, `setTimer` and `clearTimer` (defaulting to `Date.now`, `setTimeout` and `clearTimeout`) so it can be tested without fake globals.

  {research R2, FR-007, NFR-001}
- [X] T008 [TEST] [P] Create `__tests__/unit/utils/throttleLatest.test.ts` covering:
  - the first push emits immediately;
  - two pushes 500 ms apart: the second is emitted at exactly 2000 ms (TC-6);
  - 60 pushes per second for 60 s give ≤ 31 emits, each ≥ 2000 ms apart (NFR-001);
  - `cancel()` prevents the pending emit;
  - `flush()` emits immediately and restarts the window.

  {TC-6, NFR-001}
- [X] T009 [DB] [P] Add a pure helper `toStoreLocation(coords, now)` to `utils/locationUtils.ts` (the file only imports constants and types). It returns `{ latitude, longitude, accuracy: coords.accuracy || 0, heading, speed, timestamp: now }`:
  - `heading` is `null` when missing or `< 0`;
  - `speed` is `null` when missing or `< 0`.

  In `store/useGameStore.ts`, use it in `updateLocationFromGPS` (around line 2071) and `requestLocation` (around line 1848). Keep every existing rule unchanged: the throttle, the `accuracyThreshold` good-location rule and `trackUserGeography` calls. Add a comment saying the new fields are display-only. {research R4, approval (a), FR-006}
- [X] T010 [TEST] Create `__tests__/unit/utils/locationDisplayFields.test.ts` for `toStoreLocation`:
  - lat/lng are copied unchanged;
  - accuracy `undefined → 0` (today's rule);
  - `heading: -1 → null`, `speed: -1 → null`, valid values pass through;
  - `timestamp === now`;
  - the result's `latitude`/`longitude`/`accuracy` deep-equal the object the old inline code built.

  {TC-16, FR-006}
- [X] T011 [INT] [P] Add `watchDeviceHeading(onHeading, onError)` to `services/location.ts`.
  - It wraps `Location.watchHeadingAsync` and emits `{ heading: trueHeading >= 0 ? trueHeading : magHeading, accuracy }`.
  - It resolves to a subscription with `remove()`. Rejections are logged with the module's `log` (`getLogger('LocationService')`) and passed to `onError`.
  - Add a comment noting that the Android sensors need no permission and the app is portrait-locked, so no rotation compensation is needed.

  {research R5}

## Phase 3: User Story 1: Smooth, steady dot (P1, MVP) 🎯

**Goal**: the dot is one persistent marker that glides between smoothed positions. It snaps on big jumps or gaps, never loses the latest fix, shows an accuracy circle, and never moves the map or affects gameplay.

**Independent test**: replay `straight-walk.json` and `standing-scatter.json` through the controller into the layer (integration test). The dot moves continuously, scatter is damped, there is ≤ 1 message per 2 s, and no `setView` call appears. On a device: walk with the map open, and the dot glides instead of teleporting.

- [X] T012 [UI] [P] [US1] Create `utils/userLocationSmoothing.ts` as specified in data-model §2 and research R3.
  - Exports: types `SmoothingState`, `SmoothingFix`, `SmoothingOutput`, and the functions `createSmoothingState()` and `stepSmoothing(state, fix, config)`, which returns `{ state, output }`.
  - Work in local metres (equirectangular around the current state, which is fine for ≤ 50 m steps).
  - Reuse `distanceMeters` from `services/location.ts` for the snap distance. If importing it pulls `expo-location` into tests, move `distanceMeters` to `utils/distanceUtils.ts` and re-export it from `services/location.ts` instead of duplicating it.
  - Boundaries: snap when the distance is `> snapDistanceM` or the gap is `> snapGapMs`; `none` when the move is `< minMoveM`.
  - The function is pure, with no Date or React use.

  {FR-003, FR-004, FR-005}
- [X] T013 [TEST] [P] [US1] Create `__tests__/unit/utils/userLocationSmoothing.test.ts` covering:
  - the first fix snaps;
  - a gap of 10 001 ms snaps and exactly 10 000 ms glides;
  - a jump of 50.5 m snaps and exactly 50 m does not;
  - an accuracy-5 fix moves the state more than an accuracy-20 fix from the same prior (FR-003);
  - `standing-scatter.json`: the 95th-percentile distance of the output from its mean is ≤ 5 m, while the input spreads up to 15 m (TC-3);
  - `straight-walk.json`: after warm-up the output is never more than 3 s × 1.4 m/s behind the reported track (TC-4);
  - `large-jump.json` and `building-gap.json` give `snap` (TC-5);
  - changes below 1 m give `none`;
  - the unknown-velocity path (`speed: null`) still converges.

  {TC-3, TC-4, TC-5, FR-003}
- [X] T014 [UI] [US1] Create `utils/userLocationLayer.ts` with `generateUserLocationLayerJS(config)` and `generateUserLocationCSS()`. This task covers the **position** part of the contract in `contracts/webview-user-location.md`; write it in the ES5 style of `mapTemplate.ts`.
  - **Pane**: create `map.createPane('userLocationBeam')` with z-index 450, plus a dedicated `L.svg({ pane: 'userLocationBeam' })` renderer.
  - **Layers**: create them lazily on the first message.
    - The dot is an `L.marker` with a `divIcon` of class `user-location`: 20 px, `#007bff`, 3 px white border, shadow, `zIndexOffset: 1000`, `interactive: false`.
    - The accuracy circle is an `L.circle` with that renderer and `interactive: false`: fill `#007bff` @ 0.12, stroke @ 0.30, weight 1.
  - **`window.setUserLocation(msg)`**:
    - `snap` moves the layers immediately and cancels any glide.
    - `glide` animates with rAF from the currently shown lat/lng to the target over `glideMs`, using ease-out cubic. A retarget starts from the shown point. The loop stops when the glide is done (no rAF while idle).
    - It always calls `setRadius(accuracy)`, stores `window.userLocationRaw = { lat: rawLat, lng: rawLng }`, and updates any `#popup-distance-<taskId>` from the raw position using `window.calculateDistance` / `window.formatDistance`.
  - **Zoom**: on `zoomanim` set `zoomAnimating` and stop applying frames; on `zoomend` resume and shift the glide start time by the paused duration.
  - **`window.resetUserLocation()`** removes the layers and cancels rAF and timers.
  - **Guards**: no-op when `window.checkLocation === false`. Never call `setView`, `panTo` or `flyTo`.
  - **CSS**: keep `.leaflet-marker-icon.user-location { pointer-events: none }`.

  {FR-001, FR-002, FR-006, FR-008, FR-015, FR-016, research R7}
- [X] T015 [TEST] [US1] Create `__tests__/unit/utils/userLocationLayer.test.ts`.
  - **Harness**:
    - Build a minimal Leaflet stub (`L.marker`, `L.circle`, `L.divIcon`, `L.svg`, a `map` with `createPane`, `getPane`, `on`, `off`, `removeLayer`, `setView` spy). Each layer records `setLatLng`, `setRadius` and `addTo`.
    - Evaluate `generateUserLocationLayerJS(USER_LOCATION_DISPLAY)` with `new Function('L', 'window', 'document', script)` against a jsdom `window` that has `window.map` and `window.calculateDistance` / `window.formatDistance` stubs.
    - Use `vi.useFakeTimers({ toFake: ['requestAnimationFrame', 'cancelAnimationFrame', 'setTimeout', 'clearTimeout', 'Date', 'performance'] })`.
  - **Cases**:
    - The first message creates the layers at the target, with no glide.
    - `glide` reaches the target at 1000 ms, and the position at 500 ms lies strictly between from and to (TC-1).
    - A retarget at 500 ms starts from the 500 ms position, with no jump back (TC-2).
    - `snap` moves the layers immediately and cancels the glide (TC-5).
    - `setRadius` equals the accuracy and the circle follows the dot each frame (TC-7).
    - No rAF is pending after the glide completes (NFR-003).
    - During `zoomanim` → `zoomend`, no `setLatLng` calls happen and the glide completes after the paused time is added.
    - `window.checkLocation = false` gives a no-op (TC-17).
    - The `setView` spy is never called (TC-18).
    - An open popup distance element is updated from `rawLat`/`rawLng`, not from the shown position (FR-006).

  {TC-1, TC-2, TC-5, TC-7, TC-17, TC-18, NFR-003}
- [X] T016 [UI] [US1] Update `utils/mapTemplate.ts`:
  - Embed `generateUserLocationLayerJS(USER_LOCATION_DISPLAY)` inside `generateJavaScript`, only when `checkLocation !== false && options?.previewMode !== true`, after the map is created and before `window.map = map`.
  - Append `generateUserLocationCSS()` to `generateCSS()`.
  - Remove the initial dot block (lines 305-320).
  - Remove `window.updateUserLocation` (lines 722-764) and the `window.userLocationMarker` cache line (249).
  - Change the popup distance block (lines 574-581) to read `window.userLocationRaw` instead of `window.userLocationMarker.getLatLng()`.
  - Mark the unused helper `generateUserLocationMarker` as unused. Delete it only if T001 found no caller.

  {FR-006, FR-016, 003-IMPL-03}
- [X] T017 [TEST] [P] [US1] Extend `__tests__/unit/utils/mapTemplatePreviewMode.test.ts`:
  - Preview mode does not contain `window.setUserLocation`.
  - `checkLocation: false` does not contain it.
  - A geo mission contains it.
  - No variant contains `window.updateUserLocation` or creates a `user-location` marker at the initial centre.
  - `buildMapHtml` output contains the `generateCSS()` user-location rules.

  {FR-016, TC-17, 003-IMPL-03}
- [X] T018 [INT] [US1] Create `utils/mapUserLocationController.ts`. This task covers the **position** part.
  - Factory: `createMapUserLocationController({ inject, now, setTimer, clearTimer, config })`.
  - Methods: `setEnabled(bool)`, `setLive(bool)`, `onLocation(storeLocation | null)`, `pushNow(storeLocation)`, `dispose()`.
  - `onLocation` stores `latest`. When live, it pushes into `createThrottleLatest({ intervalMs: WEBVIEW_DEFAULTS.locationUpdateInterval })`; on emit it runs `stepSmoothing`, skips `none`, and injects `if (window.setUserLocation) { window.setUserLocation(<json>); } true;`. The message is `{ lat, lng, rawLat, rawLng, accuracy, mode, ageMs: timestamp ? now() - timestamp : null }`.
  - `setLive(true)` resets the smoothing and injects a `snap` of `latest`. `setLive(false)` cancels the throttle.
  - `pushNow` bypasses the throttle, steps the smoothing and injects.
  - `setEnabled(false)` injects `window.resetUserLocation()` and goes idle.
  - Export the `UserLocationMessage` type.

  {data-model §5, FR-007, NFR-001, FR-014 base}
- [X] T019 [INT] [US1] Create `hooks/useMapUserLocation.ts`: `useMapUserLocation({ webViewRef, enabled, location })`.
  - Hold the controller in a `useRef`.
  - `inject` calls `webViewRef.current?.injectJavaScript(js)` and `trackWebViewInjection()`.
  - Effects: `setEnabled(enabled)`, `onLocation(location)`; for US1, `setLive(enabled)`.
  - `dispose` on unmount.
  - Return `{ pushNow }`.
  - Log through `getLogger('MapUserLocation')`.

  {plan structure}
- [X] T020 [UI] [US1] Update `components/WebMapView.tsx`:
  - Delete the throttled location effect (lines 235-250) and `lastLocationInjectionTimeRef` (line 54).
  - Call `useMapUserLocation({ webViewRef, enabled: checkLocation, location: lastKnownLocation })`.
  - In the `requestHighAccuracyLocation` handler (around lines 545-551), replace the `window.updateUserLocation(...)` injection with `pushNow(loc)` followed by `window.centerOnMyLocation(loc.latitude, loc.longitude)`. Keep the analytics calls unchanged.
  - Also re-arm the layer in `handleWebViewLoad`: call `pushNow(latest)` if available, because injections before load are no-ops.

  {FR-007, 003-IMPL-05}
- [X] T021 [TEST] [US1] Create `__tests__/integration/mapUserLocationFlow.test.ts`.
  - **Harness**: the controller from T018 plus the real layer JS from T014, evaluated in jsdom with the same Leaflet stub. Extract the stub into `__tests__/helpers/leafletStub.ts`, shared with T015 (update T015 to import it). `inject` evaluates the injected string against that window.
  - **US1 cases**:
    - Replaying `straight-walk.json` for 60 s of fake time gives ≤ 31 `setUserLocation` calls (NFR-001).
    - The last store location is always delivered within 2000 ms (TC-6).
    - Dot positions are continuous across frames.
    - `pushNow` injects immediately, even inside the throttle window (003-IMPL-05).
    - No injected string contains `setView`, `panTo` or `flyTo` (TC-18). In WebMapView, only the 📍 path calls `centerOnMyLocation`.
    - `setEnabled(false)` gives zero location injections and a `resetUserLocation` call (TC-17).

  {TC-6, TC-17, TC-18, NFR-001}
- [ ] T022 [TEST] [US1] Extend `__tests__/e2e/mapUserLocation.test.ts`: replay `straight-walk.json` and `large-jump.json` via `page.evaluate(window.setUserLocation)` with the Playwright clock (`page.clock.install()`, then `runFor`). Assert:
  - The dot's screen position (`.leaflet-marker-icon.user-location` bounding box) moves ≤ 12 px between consecutive 16 ms steps during a glide.
  - A large jump moves it in one step.
  - The circle's SVG path bounding radius ≈ accuracy / metres-per-pixel at the current zoom, within ±2 px.
  - A `requestAnimationFrame` counter installed via `addInitScript` stays flat for 2 s after a glide ends (NFR-003).
  - `map.zoomIn()` during a glide keeps the dot's lat/lng (via `map.containerPointToLatLng` of its centre) within 1 m of the expected path.
  - Save screenshots to a temp directory.

  {TC-1, TC-5, TC-7, NFR-003, 003-IMPL-04}

**Checkpoint**: US1 is shippable on its own. The dot glides, is smoothed, and has an accuracy circle.

## Phase 4: User Story 2: Direction cone (P2)

**Goal**: a translucent beam from the dot shows the facing direction. It uses the compass when standing and the GPS course when walking, it is wider when imprecise, and it turns smoothly.

**Independent test**: a synthetic compass stream plus `junction-turn.json` through the controller into the layer. The cone follows the compass while stopped and the course while walking, there are ≤ 4 heading messages/s, and there is no cone without a source.

- [X] T023 [INT] [P] [US2] Create `utils/userHeading.ts` as specified in data-model §3 and research R5.
  - Exports: `createHeadingState()`, `onCompassSample(state, { heading, accuracy }, config)` and `onLocationFix(state, { speed, heading }, config)`, each returning `{ state, candidate }`; plus `gateHeading(state, candidate, now, config)`, returning `{ state, emit | null, retryAt | null }`; and `unwrapDeg(last, target)`.
  - Rules:
    - Hysteresis: course when `speed > 1.0` and `heading ≥ 0`; back to compass when `speed < 0.7` or the course is invalid; `none` with no source.
    - Circular EMA with α = 0.3.
    - Widths come from `coneWidthDeg`.
    - Gate: `|Δ| > 5°` or the width changed, **and** ≥ 250 ms since the last emit.

  {FR-009, FR-010, FR-011, TC-11}
- [X] T024 [TEST] [P] [US2] Create `__tests__/unit/utils/userHeading.test.ts` covering:
  - speed 1.2 with course 90 selects the course with width 35 (TC-9);
  - speed 0.8 stays on the course (hysteresis), and 0.6 returns to the compass (TC-8);
  - course `null` with a compass sample selects the compass;
  - neither source gives `none` (TC-11);
  - accuracy 3/2/1/0 maps to widths 35/60/120/180 (TC-10);
  - a 20 Hz compass stream with ±8° noise gives ≤ 4 emits/s and only > 5° changes (FR-011);
  - the final value is emitted via `retryAt`;
  - `unwrapDeg(350, 10) === 370` and `unwrapDeg(10, 350) === -10`;
  - a width change alone emits.

  {TC-8, TC-9, TC-10, TC-11, FR-011}
- [X] T025 [UI] [US2] Extend `utils/userLocationLayer.ts` with the cone.
  - An `L.marker` in pane `userLocationBeam`, `interactive: false`, with a `divIcon` of class `user-location-cone` that holds an inline SVG wedge (apex at the centre, length `coneLengthPx`, opening `widthDeg`) filled by a radial gradient from `#007bff` @ 0.45 to 0.
  - The inner `svg` uses `transition: transform ${coneRotateTransitionMs}ms ease-out`.
  - The cone moves together with the dot in every frame.
  - `window.setUserHeading(msg | null)`:
    - `null` hides it (`display: none`);
    - a width change rebuilds the path;
    - `transform: rotate(<deg>deg)` uses the unwrapped value;
    - a value sent before the dot exists is stored and applied when the dot is created.
  - `resetUserLocation` also removes the cone.

  {FR-009, FR-010, FR-010a}
- [X] T026 [TEST] [US2] Extend `__tests__/unit/utils/userLocationLayer.test.ts`:
  - The cone is created in pane `userLocationBeam`, while the dot stays in `markerPane` with `zIndexOffset: 1000`, so the dot draws over the cone and the cone sits below task markers (FR-010a).
  - `setUserHeading({ deg: 370, widthDeg: 35 })` sets `rotate(370deg)`.
  - A width change rebuilds the path.
  - `null` hides the cone and the dot still updates (TC-11).
  - A heading sent before the first location is applied when the dot is created.

  {FR-010a, TC-10, TC-11}
- [X] T027 [INT] [US2] Extend `utils/mapUserLocationController.ts` and `hooks/useMapUserLocation.ts` with heading.
  - The controller gets a `watchHeading` dependency (`watchDeviceHeading` from T011).
  - While live: subscribe and route samples to `onCompassSample`. Every emitted location fix also goes to `onLocationFix`. Candidates pass through `gateHeading`, using `setTimer` for `retryAt`. Inject `if (window.setUserHeading) { window.setUserHeading(<json>); } true;`.
  - A subscription error is logged and the cone stays hidden (`setUserHeading(null)`).
  - `setEnabled(false)` removes the subscription.
  - On becoming live, the location snap is injected before any heading.

  {FR-009, FR-011, TC-11, contract ordering}
- [X] T028 [TEST] [US2] Extend `__tests__/integration/mapUserLocationFlow.test.ts` with a fake `watchHeading` emitter:
  - a 20 Hz compass stream gives ≤ 4 `setUserHeading` injections/s;
  - `junction-turn.json` switches to the course while walking and to the compass during the stop (cone `rotate` values in the stub DOM follow);
  - a `watchHeading` rejection gives no cone while position messages continue (TC-11);
  - the first injection after `setLive(true)` is `setUserLocation` in `snap` mode.

  {TC-8, TC-9, TC-11, FR-011}
- [ ] T029 [TEST] [US2] Extend `__tests__/e2e/mapUserLocation.test.ts`:
  - After `setUserHeading({ deg: 90, widthDeg: 35 })`, the computed `transform` of `.user-location-cone svg` is a 90° rotation once the transition ends (via the clock).
  - `widthDeg: 180` gives a wider wedge path bounding box.
  - The cone's pane z-index (450) is below the `.leaflet-marker-pane` z-index (600).
  - Save screenshots of the precise and imprecise cones.

  {FR-010, FR-010a}

**Checkpoint**: US1 and US2 both work. The dot has an accuracy circle and a direction beam.

## Phase 5: User Story 3: Lifecycle and stale state (P3)

**Goal**: nothing is sent and the compass is off while the map is hidden, the game is paused or the app is in the background. On return, the latest position appears immediately. The dot turns grey when GPS has not updated for 30 s.

**Independent test**: toggle live off and on in the integration test, and inject a message with `ageMs` close to 30 s. Expect zero injections and no compass while hidden, a snap on return, and grey after the timeout.

- [X] ~~T030~~ **(withdrawn 2026-10-20, spec R3-Q1: grey state removed in T042)** [UI] [US3] Extend `utils/userLocationLayer.ts` with the stale state.
  - On each `setUserLocation`, clear the stale state and arm a timer for `max(0, staleMs − ageMs)`. `ageMs === null` means stale immediately.
  - When stale: add `user-location--stale` to the dot element and the circle path (`#9ca3af`, dot opacity 0.85, circle fill and stroke grey) and hide the cone.
  - The next message removes the class and re-shows the cone if a heading is set.
  - Add the stale CSS in `generateUserLocationCSS()`. The stale look must differ by more than hue alone (lighter, and no cone).

  {FR-012, TC-12, spec §9 accessibility}
- [X] ~~T031~~ **(withdrawn 2026-10-20, spec R3-Q1: grey state removed in T042)** [TEST] [US3] Extend `__tests__/unit/utils/userLocationLayer.test.ts`:
  - `ageMs: 0`: not stale at 29 999 ms, stale at 30 001 ms (TC-12).
  - `ageMs: 25 000`: stale after 5 000 ms.
  - `ageMs: null`: stale immediately.
  - A new message clears the stale state.
  - The cone is hidden while stale and restored afterwards.

  {TC-12, FR-012}
- [X] T032 [INT] [US3] Add the visibility and AppState gating.
  - **`components/GlobalMapView.tsx`**: compute `isUserLocationLive = isGameActive && isOnMapScreen` (paused counts as hidden) and pass it to `WebMapView` as a new optional prop `isUserLocationLive` (default `true` for other callers).
  - **`components/WebMapView.tsx`**: add it to `WebMapViewProps` and forward it to the hook.
  - **`hooks/useMapUserLocation.ts`**: add an `AppState` listener (`react-native`) and compute `live = enabled && isUserLocationLive && appState === 'active'`. This replaces the US1 `setLive(enabled)`.
  - **Controller**: `setLive(false)` cancels the throttle and any heading retry timer, removes the compass subscription and injects nothing. `setLive(true)` resets the smoothing, injects a `snap` of `latest` with its `ageMs`, then subscribes to the compass.

  {FR-013, FR-014, research R6}
- [X] T033 [TEST] [US3] Extend `__tests__/integration/mapUserLocationFlow.test.ts`:
  - After `setLive(false)`, 30 s of location updates and compass samples produce zero injections, and the fake compass subscription's `remove` was called (TC-13).
  - Simulating AppState `background` via the controller's live input gives the same result, and returning to `active` while visible resubscribes (TC-14).
  - After 60 s hidden, `setLive(true)` makes the first injection a `snap` at the latest location, and the next update is a `glide` (TC-15).
  - A paused game (live false) gives no injections (FR-013).

  {TC-13, TC-14, TC-15, FR-013}
- [X] ~~T034~~ **(withdrawn 2026-10-20: no stale state to test)** [TEST] [US3] Extend `__tests__/e2e/mapUserLocation.test.ts`:
  - Send one location with `ageMs: 0`, then `page.clock.runFor(30_500)`: the dot has class `user-location--stale` and the cone is hidden.
  - Send a new location 120 m away: the class is removed and the dot is at the new point in one step (spec edge case "stale, then a large jump").
  - Save a screenshot of the stale state.

  {TC-12, TC-5}

**Checkpoint**: all three increments are done. Full spec coverage is ready for regression and the field test.

## Phase 6: Polish and cross-cutting

- [X] T035 [INT] Regression sweep in `city-alert/`:
  - grep finds no `updateUserLocation` or `userLocationMarker` references.
  - The `components/RouteMapView.tsx` preview path embeds no user-location layer (covered by T017).
  - The non-geo mission path has no location or compass injections (covered by T021).
  - The `WebMapView` recenter effect (lines 132-155) is unchanged (TC-18).

  Run `npm run lint` in `city-alert/` and fix any lint issues in the changed files.

  {TC-17, TC-18, 003-IMPL-06}
- [X] T036 [UI] [P] Documentation:
  - Add an entry to `city-alert/docs/CHANGELOG.md` covering the smooth dot, accuracy circle, direction beam, stale grey and no updates while hidden.
  - Add a short "Player location on the map" section to `city-alert/docs/DOCUMENTATION.md`: the RN → WebView contract, where `USER_LOCATION_DISPLAY` lives, and that the display is never used by gameplay.

  {plan Phase 2 step 12}
- [ ] T037 [TEST] **Suite run 2026-10-20** (run on the user's request):
  - All 7 files of this feature pass: 126 tests, clean output.
  - `npm run test:ci`: 1472 passed, 2 failed, both **not caused by this feature**:
    - `__tests__/unit/storybook/missionTask.test.ts`: the `./i18n/simple` mock lacks `getLanguage`. It fails the same way on an unmodified HEAD worktree.
    - `__tests__/integration/storybookMissionTask.test.ts`: it reads `../city-alert-data`, where `v1/tasks/vytauto_karuna.json` has an uncommitted local change (task "15" moved).
  - The task stays open until the E2E extensions (T022, T029) pass. Original text: **The user runs the suites**: `npm run test:ci` and `RUN_MAP_E2E_TESTS=true npx vitest run __tests__/e2e/mapUserLocation.test.ts`. Fix every failure at its root cause. The output must be pristine, with no warnings or stray logs. {coding standards, 003-IMPL-06}
- [ ] T038 [TEST] **Field test** per `quickstart.md` §4: Android side-by-side with production for ~1 h in an old town, plus the iOS sanity check.
  - Tune only `USER_LOCATION_DISPLAY`.
  - Record the devices, route, battery numbers, tuning changes and the step 6 "standing still turns grey?" observation in the feature work log.
  - If the dot greys while standing still, raise it with the owner as a spec decision; do not change GPS request parameters (out of scope).

  {NFR-002, NFR-004, spec DoD}
- [ ] T039 [TEST] Run `/n-401-verify` against spec.md, plan.md and the constitution. Resolve findings, then update the spec status from Draft to Implemented. {spec DoD}

---

## Phase 7: Field test 1 follow-up (2026-10-20)

Feedback from the first field run (`npx expo start`): the dot sometimes felt stuck, especially after the map turned to landscape, and the grey state was barely visible.

- [X] T040 [INT] Compass correction for screen rotation (FR-017):
  - `screenRotationDeg()` / `toScreenHeading()` in `utils/userHeading.ts`.
  - `setScreenRotation()` in `utils/mapUserLocationController.ts`, which also resets the compass smoothing on change.
  - `hooks/useMapUserLocation.ts` follows `expo-screen-orientation` (`getOrientationAsync` + `addOrientationChangeListener`).
  - Root cause: the map screen unlocks rotation (`app/index.tsx:449-457`), contrary to research R5.
- [X] T041 [TEST] Tests for T040:
  - `__tests__/unit/utils/userHeading.test.ts`: mapping and correction math.
  - `__tests__/integration/mapUserLocationFlow.test.ts`: landscape right/left, and smoothing restart on rotation.
- [X] T042 [UI] Remove the stale/grey state (FR-012 withdrawn):
  - The timer, class, CSS and grey colours are gone from `utils/userLocationLayer.ts`.
  - `staleMs` is gone from `USER_LOCATION_DISPLAY`, and `ageMs` from the message and contract.
  - The tests were updated, including a new "no separate stale look" test.
- [X] T043 [INT] Field diagnostics with no behaviour change:
  - A DEBUG "Map position" log in the controller (`mode`, `accuracyM`, `speedMps`, `courseDeg`, `fixAgeS`, `gain`, `cone`).
  - A DEBUG "GPS fix not used as good location" log in `store/useGameStore.ts` `updateLocationFromGPS`.
  - The integration test captures `console.debug` and asserts the log.
- [X] T044 [UI] Spec Round 3 clarifications, revision notes in research, data model, contract and plan, updated quickstart §4 (steps 6 and 6a), changelog.
- [ ] T045 [TEST] **The user runs field test 2** (quickstart §4, including steps 6 and 6a). It confirms the landscape sign, then the stuck-dot cause is decided from the logs.

## Implementation notes (deviations from the task text)
- **T012**: the snap distance uses the existing pure `utils/distanceUtils.ts` `calculateDistance`, not `services/location.ts` `distanceMeters`. That keeps `expo-location` out of the unit tests without moving code.
- **T012 / T005**: `minMoveM` was raised from 0.5 to 1.0 m after simulating the fixtures (research R3). Standing glides halved; walking is unaffected.
- **T018 / T020**: the controller has an extra `resync()`. After a WebView (re)load the page has no layer, but the filter would report `none` for an unchanged position. `resync()` resets the smoothing and snaps the latest position, and `handleWebViewLoad` calls it instead of `pushNow(latest)`.
- **T019 / T032**: the hook's effect cleanup calls `setLive(false)`, not `dispose()`. React StrictMode re-runs effects on the same controller, and a permanent dispose would silence it.
- **T032**: `live` uses `appState !== 'background'`, not `=== 'active'` (see research R6).
- **T015 / T031**: "no animation" is asserted with a `requestAnimationFrame` spy, because the stale timer is a legitimate pending `setTimeout`.

## Dependencies

### Task Dependencies
- T001 → before T016 and T020 (callers must be known before removing `updateUserLocation`)
- T002 → T003 → T004 (gate) → T022, T029, T034, T037 (E2E)
- T005 → T012, T014, T018, T023, T025, T030 (constants)
- T006 → T013, T021, T022, T028 (fixtures)
- T007 → T008, T018
- T009 → T010; T009 → T018 (the controller reads `timestamp`, `speed` and `heading`)
- T011 → T027
- T012 → T013, T018
- T014 → T015, T016, T021; T016 → T017, T020
- T018 → T019 → T020 → T021
- **US2**: T023 → T024, T027; T025 (after T014) → T026; T027 (after T018, T019, T011) → T028; T029 needs T025 and T004
- **US3**: T030 (after T025) → T031; T032 (after T027) → T033; T034 needs T030 and T004
- T035–T039 after all story phases; T038 after T037; T039 last

### Story Dependencies
- US1 depends only on Setup and Foundational.
- US2 depends on US1's layer (T014) and controller (T018/T019). Its pure heading logic (T023/T024) can start in parallel with US1.
- US3 depends on US1 (layer, controller) and, for the cone-hide-on-stale behaviour, on US2's cone (T025).

### Work Stream Dependencies
- [UI] WebView layer (T014, T025, T030) and [INT] RN core (T007, T012, T023) run in parallel. The contract in `contracts/webview-user-location.md` decouples them.
- [INT] controller and wiring (T018–T020, T027, T032) need both.
- [TEST] integration and E2E need [INT]. Unit tests go along with each unit.

## Parallel Execution Examples

### Batch A: right after T005 and T006
```
T007 [INT] utils/throttleLatest.ts
T009 [DB]  utils/locationUtils.ts + store fields
T011 [INT] services/location.ts watchDeviceHeading
T012 [UI]  utils/userLocationSmoothing.ts
T023 [INT] utils/userHeading.ts            (US2 pure logic, can start early)
```

### Batch B: tests for Batch A
```
T008  __tests__/unit/utils/throttleLatest.test.ts
T010  __tests__/unit/utils/locationDisplayFields.test.ts
T013  __tests__/unit/utils/userLocationSmoothing.test.ts
T024  __tests__/unit/utils/userHeading.test.ts
```

### Cross-stream
```
Executor 1 (UI):  T014 → T015 → T016 → T017   (WebView layer + template)
Executor 2 (INT): T018 → T019 → T020 → T021   (controller + wiring, after T007/T009/T012)
```

## Implementation Strategy

1. **Spike first** (T001–T004). This confirms that the E2E approach works before investing in it.
2. **MVP = US1** (through T022). It fixes the reported problem: the jumping dot in old towns. It can be field-checked on its own before the cone exists.
3. **US2** adds the beam. **US3** adds gating, which saves wasted work and the compass, and adds the stale grey.
4. **Field test and tuning** (T038). The constants change in one place only.

## Notes
- Do not change GPS request parameters, the store throttle or any gameplay location logic (spec "Out of Scope", research R2).
- All WebView JS stays ES5-style strings (`var`, no optional chaining), to match `mapTemplate.ts` and older Android WebViews.
- No `Function.prototype.toString()` to move TS into the WebView, because Hermes returns bytecode (research R1).
- Do not commit; the user handles git.

## Task Completeness Checklist
- [x] Every FR (001–016, 010a) maps to an implementation task and a test task
- [x] Every TC (1–18) is covered by at least one unit, integration or E2E test task
- [x] NFR-001/003 have automated tests; NFR-002/004 are covered by the field test (T038)
- [x] The contract functions (`setUserLocation`, `setUserHeading`, `resetUserLocation`) are implemented (T014, T025) and tested (T015, T026, T021)
- [x] Data-model entities each have a task: StoreLocation T009, SmoothingState T012, HeadingState T023, Controller T018, Layer T014
- [x] The implementation-conflict check is first (T001)
