# Research: Smooth User Location on the Mission Map

**Feature**: `003-smooth-user-location` | **Date**: 2026-10-19 | **Plan**: [plan.md](./plan.md)

> **Revision 2026-10-20 (after the first field test, spec Clarifications Round 3)**:
> - The stale/grey state (FR-012) is **withdrawn**. Everything below about `staleMs`, `ageMs`, `user-location--stale` and grey colours is historical. The dot stays blue with its accuracy circle.
> - **R5 correction**: the map screen unlocks rotation (`app/index.tsx`, `ScreenOrientation.unlockAsync()`), so the "portrait-locked, no rotation compensation" finding was wrong. The compass heading is now turned by the screen rotation: `LANDSCAPE_RIGHT` (Android `ROTATION_90`) +90°, `LANDSCAPE_LEFT` (`ROTATION_270`) +270°, `PORTRAIT_DOWN` +180° (`utils/userHeading.ts` `screenRotationDeg`, FR-017). The sign is to be confirmed in the next field test.
> - "Dot felt stuck": the cause is not confirmed. DEBUG diagnostics were added: `MapUserLocation` "Map position" per message, and `GameStore` "GPS fix not used as good location". The display rule is unchanged until more field data exists.

All findings come from reading the code (`city-alert` at branch `prod`) and the installed `expo-location` 19.0.x sources in `node_modules`. MCP sources (Atlassian, Context7) were not used: no Jira/Confluence input exists for this feature, and the library behaviour that matters was read directly from the installed native code.

---

## R1. Where the smoothing, animation and heading logic run

**Decision**: Split by cost and testability.
- **React Native side (pure TypeScript):** throttling, position smoothing, snap decisions, heading choice and heading gating. These run at most once every ~2 s for positions and ≤4/s for heading.
- **WebView side (Leaflet):** the per-frame glide, accuracy circle, cone rendering, stale timer and zoom handling.

**Rationale**:
- The per-frame work (≈60 fps for ~1 s after each fix) must not cross the bridge or run on the RN JS thread (NFR-002). Animating inside the WebView keeps it out of the RN JS thread.
- The filter math must be unit-tested against recorded fix sequences (DoD). Shipping it inside the HTML string would make it testable only by evaluating strings, and `Function.prototype.toString()` cannot be used to move a TS function into the WebView, because Hermes release builds return `[bytecode]`.
- One filter step every ~2 s on the RN thread is negligible next to the work that already runs per fix (`updateLocationFromGPS` → Zustand `set` → `GlobalMapView` re-render).

**Alternatives considered**:
- *Everything inside the WebView*: no RN cost, but the core logic would be untestable outside a browser, and it would mean a second copy of the geometry helpers.
- *Everything in RN (including animation via frequent injections)*: violates NFR-001/NFR-002 (≥10 injections/s).

---

## R2. Feeding the display: throttle that never drops the latest fix (FR-007, TC-6, NFR-001)

**Current behaviour**:
- `components/WebMapView.tsx:236-250`: a leading-edge throttle. A fix that arrives less than 2000 ms after the previous injection is dropped and never retried.
- `store/useGameStore.ts:2056-2085` (`updateLocationFromGPS`): a second leading-edge throttle of 2000 ms (`LOCATION_CHECK_DEFAULTS.locationUpdateThrottle`). The two clocks are independent, so with ±50 ms jitter the map often sees one fix in 4 s.

**Decision**: Replace the WebMapView throttle with a **leading + trailing "latest wins" throttle** (`utils/throttleLatest.ts`):
- The first fix goes out immediately.
- A fix inside the window replaces the pending one.
- The pending fix is sent when the window ends.

The interval stays at `WEBVIEW_DEFAULTS.locationUpdateInterval` = 2000 ms, so there is still at most one position message per 2 s (NFR-001).

The **store throttle is left unchanged**. It feeds gameplay (distance checks, zones, "I'm here", analytics), and changing gameplay location logic is out of scope (spec §4). Its effect on the display is bounded: the next GPS fix (Android interval 1 s, `distanceInterval` 1 m) is accepted, so the latest store position is at most ~1 GPS interval behind the newest raw fix. Every store update now reaches the map (TC-6 is asserted at the WebMapView boundary).

**Alternatives considered**:
- *Read raw fixes from `services/location.ts` directly for display*: bypasses the store throttle, but the module has a single callback slot owned by the store. A second subscriber would be a structural change to a gameplay-critical service.
- *Debounce (trailing only)*: adds a constant 2 s delay to every fix, which conflicts with TC-4.

---

## R3. Position smoothing algorithm (FR-003, FR-004, FR-005, TC-3, TC-4, TC-5)

**Decision**: A **velocity-aided, accuracy-weighted Kalman filter** with an isotropic 2D position state, worked in local metres. File: `utils/userLocationSmoothing.ts`, pure, with no React or Expo imports.

```
state: x (lat,lng), P (variance, m²), tLast
on fix z (lat,lng, accuracy a, speed v, course c, t):
  dt = t - tLast
  if first || dt > SNAP_GAP_MS || dist(z, x) > SNAP_DISTANCE_M:
      x = z; P = max(a, A_MIN)²; return { pos: x, mode: 'snap' }
  // predict
  if v ≥ V_MOVING && c ≥ 0:   x = x + v·dt·(sin c, cos c);  P += Q_MOVING·dt
  else if v ≥ 0 (valid):      P += Q_STATIONARY·dt
  else (unknown velocity):    P += Q_UNKNOWN·dt
  // update
  R = max(a, A_MIN)²;  K = P / (P + R)
  x = x + K·(z − x);   P = (1 − K)·P
  return { pos: x, mode: dist(x, shown) < MIN_MOVE_M ? 'none' : 'glide' }
```

**Rationale**:
- *Accuracy-weighted (FR-003):* `R = accuracy²`, so a 5 m fix pulls ~16× harder than a 20 m fix.
- *Velocity-aided (FR-004, TC-4):* the fused provider gives Doppler-derived `speed` and `heading` (course) with each fix. A constant-position filter must trade lag against damping. For example, keeping lag ≤ 2 s at 2 s fix spacing needs K ≥ 0.5, which removes only ~40% of the scatter. Predicting with the reported velocity removes the walking lag and lets the process noise stay low enough to damp scatter strongly while standing.
- *Starting values* (all in `USER_LOCATION_DISPLAY`, tuned in the field test, spec §5):

| Constant | Value |
|----------|-------|
| `A_MIN` | 3 m |
| `V_MOVING` | 0.5 m/s |
| `Q_STATIONARY` | 0.5 m²/s |
| `Q_MOVING` | 4 m²/s |
| `Q_UNKNOWN` | 9 m²/s |
| `SNAP_DISTANCE_M` | 50 m |
| `SNAP_GAP_MS` | 10 000 ms |
| `MIN_MOVE_M` | 1.0 m (raised from 0.5 m during implementation: halves invisible ~1 px glides while standing, no effect on walking) |

  With white 10 m noise and a stationary player, steady-state K ≈ 0.1, so the shown scatter is ≈ 2–3 m. Real urban multipath is time-correlated, so the field test is authoritative.
- *Snap check against the predicted/shown position:* this covers the edge case "stale, then a large jump".
- *`MIN_MOVE_M` dead-band:* a stationary player with tiny filtered changes produces **no** message, so the WebView stays idle (NFR-003).

**Alternatives considered**:
- *Exponential moving average*: simple, but it ignores accuracy and either lags or jitters.
- *Full constant-velocity Kalman (4-state)*: estimates velocity that the OS already provides more accurately (Doppler), at higher complexity.
- *Map-matching / street snapping*: out of scope (spec §4).

---

## R4. Data the filter and heading need from the store

**Current behaviour**: the location objects in the store keep only `{ latitude, longitude, accuracy }` (`useGameStore.ts:1848-1852`, `2071-2075`). GPS `coords.heading`, `coords.speed` and the fix time are dropped. `GlobalMapView` passes `lastKnownGoodLocation ?? lastKnownLocation` to the map (`GlobalMapView.tsx:141`).

**Decision**: Add three optional fields to the store's location object in `updateLocationFromGPS` and `requestLocation`. The change is additive only:
- `heading`: `coords.heading`, or `null` when unknown or negative.
- `speed`: `coords.speed`, or `null` when unknown or negative.
- `timestamp`: `Date.now()` at the moment the store accepted the fix.

Gameplay code reads only `latitude`, `longitude` and `accuracy`, so its behaviour is unchanged (FR-006, TC-16). The display keeps today's source rule (`good ?? any`, spec edge case "Position worse than 20 m").

*Stale semantics*: staleness is measured from `timestamp` of the location the map shows. If only poor (>20 m) fixes arrive, the shown good location ages and turns grey after 30 s. That is correct, because the dot then really shows an old position.

*Persisted value*: `lastKnownLocation` is persisted. After an app restart, `timestamp` is old, so the first display shows a grey dot until a fresh fix arrives. That is the correct state. Objects without `timestamp` (older persisted data) are treated as "age unknown → stale".

**Alternatives considered**: a separate display-only store slice. That means more state and a second write per fix, for no gain.

> ⚠️ Touches a shared component (`useGameStore`). This is an additive change, flagged for approval per CLAUDE.md "Ask first: modifying shared components".

---

## R5. Compass source and behaviour (FR-009, FR-010, FR-011, TC-8…TC-11)

**Findings (installed `expo-location` 19.0.x)**:
- `Location.watchHeadingAsync(cb)` returns `{ trueHeading, magHeading, accuracy }`. It is already a dependency, so **no new package** is needed.
- The `accuracy` scale is 0–3 on both platforms:
  - iOS: `normalizeAccuracy` in `ios/LocationUtils.swift` maps 3 to < 20°, 2 to < 35°, 1 to < 50° and 0 to > 50°.
  - Android: it is `SensorManager` calibration status (3 high … 0 unreliable).
- **Android**: magnetometer + accelerometer at `SENSOR_DELAY_NORMAL`. The native code emits only when the change is > ~2° and > 50 ms apart (`LocationModule.kt:571`), so at most ~5 events/s. It applies **no low-pass filter**, so readings are noisy. It requests one high-accuracy location only if no last-known location exists (to compute declination), so the extra GPS cost is negligible. No permission is needed for the sensors. `trueHeading` is `-1` without location permission.
- **iOS**: `CLLocationManager.startUpdatingHeading`. No extra permission is needed.
- ~~The app is portrait-locked (`app.config.js:25`), so no screen-rotation compensation is needed.~~ Wrong for the map screen, which unlocks rotation. See the revision note at the top.

**Decision**:
- A thin wrapper `watchDeviceHeading(cb)` in `services/location.ts` (same module as the GPS watch). It uses `trueHeading`, falling back to `magHeading` when `trueHeading < 0`.
- Heading logic in `utils/userHeading.ts` (pure):
  - **Source selection with hysteresis**: GPS course while `speed > 1.0 m/s` (enter) and until `speed < 0.7 m/s` (exit), if `heading ≥ 0`. Otherwise the compass. No source available means no cone (TC-11).
  - **Compass smoothing**: circular EMA on (sin, cos), α = 0.3, which removes Android sensor noise.
  - **Gate (FR-011)**: send only if the change from the last sent heading is > 5° **and** ≥ 250 ms have passed. The last value is delivered with a trailing send, so the cone settles on the true final direction.
  - **Unwrapping**: the sent angle is unwrapped against the previous one (e.g. 350° → 370°, not 10°), so the WebView's CSS rotation transition always turns the short way.
  - **Cone width**: compass accuracy 3 → 35°, 2 → 60°, 1 → 120°, 0 → 180°. GPS course → 35° (FR-010, FR-010a).
- No calibration prompt (spec, Clarification R1-Q2).

**Alternatives considered**: `expo-sensors` Magnetometer with our own tilt compensation. That is a new dependency and more code, and the expo-location heading already gives true north with calibration status.

**Risk**: `SensorManager.getOrientation` azimuth gets unstable when the phone is held near-vertical. Mitigation: the smoothing above, and the wide cone at low accuracy. To be verified in the field test.

---

## R6. Visibility gating and lifecycle (FR-013, FR-014, TC-13…TC-15)

**Current behaviour**:
- `GlobalMapView` keeps the map mounted and hides it with `opacity: 0`.
- `isVisible = (ACTIVE || PAUSED) && pathname === '/'` (`GlobalMapView.tsx:67`).
- Location injections continue while hidden.

**Decision**:
- Add a new prop `isUserLocationLive = isGameActive && isOnMapScreen` (paused counts as hidden, per FR-013). `WebMapView` passes it, together with `checkLocation`, to a framework-free controller (R8).
- AppState is tracked inside the controller's hook wrapper.
- `live = enabled (checkLocation) && isUserLocationLive && appState !== 'background'`. Only background counts: iOS `inactive` is a brief transition (Control Center, call banner) and `currentState` can be `unknown` at launch.
- While **not live**: no position or heading injection, the compass subscription is removed, and the pending throttle send is cancelled.
- On **becoming live**: reset the filter, send the latest store location as `mode: 'snap'` with its `ageMs`, and start the compass (TC-15).

---

## R7. WebView rendering (FR-001, FR-002, FR-008, FR-010a, FR-012, zoom edge case)

**Current behaviour**:
- `utils/mapTemplate.ts:723-764` removes and re-creates the `L.marker` on each update.
- An initial dot is created at the map's initial centre (`mapTemplate.ts:308-320`). That can be the first task, not the player.
- `LEAFLET_CONFIGURATION.preferCanvas` puts vector layers (alert circle) on one shared canvas.

**Decision**: A new generator `utils/userLocationLayer.ts` → `generateUserLocationLayerJS()`, embedded by `generateJavaScript` when `checkLocation !== false && !previewMode`. It exposes the contract in [contracts/webview-user-location.md](./contracts/webview-user-location.md). Choices:
- **Created once, moved with `setLatLng`.** The layers are created lazily on the first location message. No dot is drawn at the mission centre before a real fix.
- **Glide**: a `requestAnimationFrame` loop interpolates lat/lng from the *currently shown* position to the target over `glideMs` (1000 ms, ease-out cubic). A new target mid-glide restarts from the shown point (TC-2). The loop stops when the glide is done, so the WebView does no idle work (NFR-003).
- **Panes and z-order (FR-010a)**:
  - A custom pane `userLocationBeam` with z-index 450, which sits above `overlayPane` 400 (alert circle) and below `markerPane` 600 (task markers). It holds the accuracy circle (`L.circle` with its **own** `L.svg({ pane })` renderer, so per-frame updates do not repaint the shared canvas) and the cone (`L.marker` + `divIcon` with an inline SVG wedge and a radial gradient).
  - The dot stays in `markerPane` with `zIndexOffset: 1000` and `interactive: false`, as today, so it is drawn on top of the cone.
- **Cone rotation**: CSS `transform: rotate(<unwrapped>deg)` with `transition: transform 250ms ease-out` on the inner SVG, not on the Leaflet marker element. That avoids conflicts with Leaflet's own transforms.
- **Zoom**: during animated zoom (`zoomanim` … `zoomend`), frames are not applied and the glide clock is paused. Leaflet then repositions the layers itself, which avoids the drift or lag the spec edge case forbids. Pinch zoom goes through `_move` and marker `update`, so it needs no special handling.
- **Stale (FR-012)**: a timer fires at `staleMs − ageMs`. When stale, the dot and circle get the class `user-location--stale` (grey, lighter) and the cone is hidden. The difference is more than hue alone (spec §9 accessibility). A fresh message clears the class.
- **Popup distance (FR-006)**: the distance in task popups is computed from the **reported** position carried in the message (`raw`), not from the animated marker. Today it reads `userLocationMarker.getLatLng()` (`mapTemplate.ts:574-581`).

**Visual values (spec §5, resolved here)**:

| Element | Value |
|---------|-------|
| Dot | 20 px, `#007bff`, 3 px white border, shadow (unchanged look) |
| Dot (stale) | `#9ca3af`, opacity 0.85, no cone |
| Accuracy circle | fill `#007bff` @ 0.12, stroke `#007bff` @ 0.30, weight 1; stale: `#9ca3af` |
| Cone | length 36 px (~3.6 dot radii), radial gradient `#007bff` @ 0.45 → 0, width 35°/60°/120°/180° |

The blue stays, rather than switching to the brand green: players already read today's blue dot, and green is the app's action colour (buttons, completed states).

**Alternatives considered**:
- *CSS transition on marker position*: breaks during Leaflet zoom animation.
- *`Leaflet.Marker.SlideTo` / Leaflet plugins*: a new dependency for ~40 lines of code.
- *Accuracy circle drawn inside the divIcon in pixels*: does not scale during zoom animation.

---

## R8. Testable structure for the RN orchestration

**Constraint**: the Vitest setup mocks `react-native`. Existing component tests do not render RN trees (e.g. `__tests__/unit/components/TaskActiveScreen.test.tsx`), so hook tests that use the RN renderer are not a reliable pattern here.

**Decision**: `utils/mapUserLocationController.ts`. This is a plain TS factory `createMapUserLocationController({ inject, now, setTimer, clearTimer, watchHeading })` with these methods:
- `setEnabled`
- `setLive`
- `onLocation(storeLocation)`
- `pushNow(storeLocation)` (📍 button)
- `dispose()`

`hooks/useMapUserLocation.ts` is a thin wrapper that wires props, AppState and the WebView ref into the controller.

Integration tests drive the controller together with the real WebView layer script, evaluated in jsdom with a minimal Leaflet stub. That gives an end-to-end test of the RN→WebView message path without a device.

---

## R9. E2E testing approach

**Findings**: there is no device E2E framework (Detox/Maestro). Existing E2E is opt-in Playwright, driving the real UI in Chromium (`__tests__/e2e/storybookScreenshot.test.ts`, `RUN_STORYBOOK_SCREENSHOT_TESTS=true`). `playwright` is already in `node_modules`.

**Decision**:
- Move the HTML document assembly out of the `WebMapView` `useMemo` into a pure `buildMapHtml(...)` in `utils/mapTemplate.ts`. This is behaviour-preserving.
- Add an opt-in E2E test `__tests__/e2e/mapUserLocation.test.ts` (`RUN_MAP_E2E_TESTS=true`). It loads the real map HTML (real Leaflet from unpkg) in Playwright Chromium, replays a recorded walk through `window.setUserLocation` / `window.setUserHeading`, and asserts the following:
  - the dot position is continuous across frames (no jump > N px per frame)
  - snap on large jumps
  - the accuracy circle radius matches
  - the cone rotation and width
  - grey after the stale timeout
  - no rAF activity when idle
  - the dot stays geographically fixed during an animated zoom

  It also saves screenshots for the visual review.
**Why a browser works here although the app does not target web**: the test never runs the app. It loads only the map HTML, which is already a plain HTML + Leaflet page that `WebMapView` gives to the WebView (`source={{ html }}`). Android System WebView is Chromium, the same engine Playwright uses.

The HTML is safe outside React Native:
- The console overrides guard `window.ReactNativeWebView` (`mapTemplate.ts:212-225`).
- Unguarded `postMessage` calls run only on 📍 or popup button clicks. A stub covers them if needed.
- `useGameStore` is mocked, as in `mapTemplatePreviewMode.test.ts`.

**Known E2E limits**:
- Map tiles are blocked via `page.route`, because they are not needed and the OSM Referer/UA rules would make them flaky.
- iOS WebKit is not covered; that is left to the iOS sanity check in the field test.
- The test needs network access, because Leaflet is loaded from unpkg.

**Feasibility spike**: the first task loads the generated HTML in Playwright and asserts that `window.map` initialises. The user runs it. If it fails, this decision is revisited before further E2E work.

- Native parts (real compass, real GPS, battery) are verified by the **field test** in [quickstart.md](./quickstart.md). That is the DoD item that no automated test can cover.

---

## R10. Map-follow regression guard (FR-015, TC-18)

**Finding**: the `WebMapView` recenter effect (`WebMapView.tsx:132-155`) pans whenever `center` changes. `center` comes from `mapCenter`, which is set once from the first fix (`app/index.tsx:221-250`) and on next-task navigation (`app/index.tsx:506`). Only before `mapCenter` is set does it fall back to the live location. Today the map does not follow the player.

**Decision**: no behaviour change. Add a regression test asserting that location updates alone never produce a `setView` / `panTo` injection. The new pipeline must never call them, except through the 📍 button's existing `centerOnMyLocation`.

---

## R11. Battery (NFR-004)

**Assessment**:
- GPS request: unchanged.
- New compass: two low-rate sensors (`SENSOR_DELAY_NORMAL`), only while the map is visible and in the foreground.
- WebView animation: ≤ 1 s of rAF per accepted fix (≤ 50% duty while walking, 0% when standing still because of the dead-band).
- Removed: marker re-creation every 2 s.

The net effect is expected to be comparable. It is verified only by the side-by-side field test (quickstart §4). No AI estimate is given.

---

## Resolved unknowns summary

| Unknown | Resolution |
|---------|-----------|
| Where smoothing/animation runs | R1: filter in RN, animation in WebView |
| Testability of WebView code | R7/R8/R9: layer generator evaluated in jsdom + Playwright E2E |
| Compass API / new dependency | R5: `expo-location` `watchHeadingAsync`, no new dependency |
| Heading/speed/time availability | R4: additive fields in store location object (approval flagged) |
| Visibility signal | R6: `isGameActive && onMapScreen && AppState active && checkLocation` |
| Cone rendering & z-order | R7: custom pane 450 + divIcon SVG wedge; dot stays in markerPane |
| Visual values (spec §5) | R7 table |
| Smoothing algorithm and starting values | R3 table; final tuning in field test |
