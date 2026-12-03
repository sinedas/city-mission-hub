# Player Location on the Native Map: Analysis

**Scope**: the player indicator on the in-game map `components/NativeMapView.tsx` (react-native-maps 1.20.1, `PROVIDER_GOOGLE`, iOS + Android, branch `reactmap`).
**Questions**:
1. Can we have a bigger blue dot and a bigger direction triangle?
2. Does Google's own dot move smoothly by itself, and what can be reused from spec 003?

**Method**: we read the app code, the installed `react-native-maps` native sources (`node_modules/react-native-maps/{android,ios,lib}`), the `expo-location` native code, and the official Google Maps SDK references. Nothing was run on a device. Claims we could not check are marked **[UNVERIFIED]**.

---

## 1. Summary and recommendation

- **Google's dot cannot be made bigger.** Neither SDK has a size, colour or icon API for the My Location layer.
  - Android `GoogleMap`: only `setMyLocationEnabled`, `setLocationSource`, `getMyLocation` and the click/change listeners.
  - iOS `GMSMapView`: only `myLocationEnabled` and `myLocation`.
  - react-native-maps exposes no styling prop for it either.
  - The same is true of Google's direction chevron. A bigger dot and a bigger triangle are only possible by **hiding Google's layer and drawing our own player marker**.
- **Hiding Google's dot also removes `onUserLocationChange`, on both platforms.**
  - Android: the event comes from `GoogleMap.OnMyLocationChangeListener` (`MapView.java:265-283`), which is tied to the enabled layer (`MapView.java:650-656`).
  - iOS: it is KVO on `GMSMapView.myLocation` (`AIRGoogleMap.m:110-113`, `:880-895`), which Google documents as nil while `myLocationEnabled` is NO.
  - So a custom indicator must be fed from the expo-location watch that already runs (`services/location.ts:58-64`).
- **Smoothness of Google's dot today**:
  - Android: Google's layer asks the fused provider for **one fix per 5000 ms** by default (`FusedLocationSource.java:28-30`, `MapManager.java:209-216`). The app does not set `userLocationUpdateInterval`/`userLocationFastestInterval`. Whether the dot in practice moves faster, by piggybacking on expo's ~900 ms request, depends on the implicit minimum interval of `LocationRequest` in play-services-location 21.0.1 **[UNVERIFIED]**.
  - Neither SDK documents any animation between fixes **[UNVERIFIED either way; needs an on-device check]**.
  - iOS: the GMS SDK runs its own CoreLocation session. react-native-maps cannot tune its rate (the props are Android-only).
- **Our white ring and Google's dot are not driven by the same fix.**
  - The ring follows the store (`GlobalMapView.tsx:153`). The store is fed by **both** expo (~900 ms) and Google (≥ 5 s on Android, unless piggybacking happens) through one leading-edge 900 ms throttle (`useGameStore.ts:2107-2137`).
  - The comment at `NativeMapView.tsx:482-484`, "cannot drift apart by more than one throttle tick", does not hold if Google's layer really updates only every 5 s on Android. A walking player would see the ring step ahead of the dot. This is not observed yet; it is derived from the code.
- **Recommendation**: build a **custom player indicator**:
  - two **image-based** markers (a dot and a flat heading cone rotated by the `rotation` prop) plus a `<Circle>` for accuracy;
  - `showsUserLocation={false}`, with expo-location as the only feed;
  - port the pure TypeScript modules from spec 003, which are already implemented on branch `001_smooth_navigation` (smoothing filter, heading logic, throttle).

  Glide per platform:
  - **Android**: native `animateMarkerToCoordinate` (an `ObjectAnimator` on the UI thread, `MapMarker.java:304-318`).
  - **iOS (Google provider)**: that command is **not implemented** in 1.20.1, so iOS needs either a JS-driven glide or accepting ~1 Hz steps of already-smoothed positions (open decision, §7).

  Overall complexity: **MEDIUM-HIGH**.

  A **LOW**-complexity interim step improves only smoothness and sync, not size: set the Android interval props to 1000 ms and drive the ring from Google's own events.

---

## 2. Current behaviour per platform

### 2.1 Wiring in the app

| Piece | Where | Behaviour |
|---|---|---|
| Google layer on | `NativeMapView.tsx:453` | `showsUserLocation={!!checkLocation}` |
| Feed to store | `NativeMapView.tsx:139-160`, `:454` | `onUserLocationChange` → `updateLocationFromGPS(…, false)`; also stores raw coord in `blueDotRef` (used only by recenter) |
| Backup feed | `NativeMapView.tsx:128-131` → `services/location.ts:58-64` | `watchPositionAsync({ accuracy: High, distanceInterval: 1, timeInterval: 900 })` |
| Store throttle | `store/useGameStore.ts:2107-2137`, `constants/gameDefaults.ts:172` | Leading-edge: a fix within 900 ms of the last *accepted* one is dropped, whichever source sent it. Stores only `{latitude, longitude, accuracy}`. `heading`/`speed`/`timestamp` are discarded |
| White ring | `NativeMapView.tsx:486-498`, styles `:571-584` | 28 px hollow `View` marker at `lastKnownLocation`. `tracksViewChanges` true for 750 ms, then false (`:222-229`). zIndex 1, tasks zIndex 2 |
| Ring source | `GlobalMapView.tsx:153` | `lastKnownLocation ?? lastKnownGoodLocation` (latest fix, not accuracy-gated) |
| Heading | none | No compass or heading code in the app. Any arrow shown comes from Google |
| Camera | `NativeMapView.tsx:233-254` | Does not follow the player (by design, same as Leaflet) |

### 2.2 Android (react-native-maps → Google Maps SDK)

- **Location source**: react-native-maps installs its own `FusedLocationSource` as the layer's source (`MapView.java:651-655`).
  - It is built with `PRIORITY_HIGH_ACCURACY` and `setInterval(5000)` (`FusedLocationSource.java:28-30`), and `requestLocationUpdates` runs on `activate` (`:65`).
  - It emits the cached last location first (`:49-56`).
- **Props** (`MapManager.java:204-216`, `lib/MapView.d.ts:536-564`):

  | Prop | Default |
  |---|---|
  | `userLocationPriority` | `high` |
  | `userLocationUpdateInterval` | 5000 |
  | `userLocationFastestInterval` | 5000 |

  - The JS side sets no defaults (`lib/MapView.js` has no `userLocation*` entries).
  - `@ReactProp defaultInt` is normally used only when a prop is reset, not at first mount. So with the props omitted, `setFastestInterval` is probably never called, and the fastest interval is whatever play-services-location 21.0.1 derives implicitly. The legacy API used `interval/6`; the Builder API may use "equal to interval" **[UNVERIFIED; docs fetch did not settle it]**.
  - Consequence:
    - If the implicit minimum is ~833 ms, Google's dot gets the ~1 s fixes that expo's request causes anyway.
    - If it is 5000 ms, Google's dot updates every ~5 s.
- **Timing of prop changes**: the setters only mutate the shared `LocationRequest` object (`FusedLocationSource.java:33-43`). It is read when `requestLocationUpdates` runs in `activate()`. If `showsUserLocation` is applied before the interval props, the first activation uses 5000 ms until the next `setLocationSource` (for example `onHostResume`, `MapView.java:438-444`) **[UNVERIFIED ordering; prop application order is not guaranteed]**.
- **Event payload**: `MapView.java:265-283` sends `latitude`, `longitude`, `altitude`, `timestamp`, `accuracy`, `speed`, `heading = location.getBearing()` and `isFromMockProvider`.
  - `heading` is the **GPS course**, not the compass.
  - It fires for every location the layer accepts; react-native-maps does no throttling.
- **Pause**: on `onHostPause`, `setMyLocationEnabled(false)` (`MapView.java:453-458`). The layer and its event stop in the background.
- **Direction indicator**: Google's docs say the location is shown "as a small blue dot if the device is stationary, or as a chevron if the device is moving".
  - The layer receives only `Location` objects from our `LocationSource`, so the chevron direction is most likely `Location.getBearing()` (course), which is absent or unstable when standing.
  - Whether the SDK also reads sensors itself is **[UNVERIFIED]**.
  - In practice: **no reliable "which way am I facing" when standing**.
- **Animation between fixes**: not documented **[UNVERIFIED]**. Community reports describe the Android dot as "jumping". Check on a device (§7).

### 2.3 iOS (react-native-maps → GoogleMaps 8.4.0)

- `showsUserLocation` → `GMSMapView.myLocationEnabled` (`AIRGoogleMap.m:566-568`). The GMS SDK owns its CoreLocation session.
- The interval and priority props are documented "iOS: Not supported" (`lib/MapView.d.ts:541, 551, 561`). **We cannot tune Google's rate on iOS.**
- `onUserLocationChange` comes from KVO on `myLocation` (`AIRGoogleMap.m:110-113`, `:876-895`). The payload has `heading = location.course` (GPS course again), `speed`, `accuracy`, `altitudeAccuracy` and `timestamp`.
- Whether the iOS dot shows a compass heading beam, and whether it animates between fixes, is **[UNVERIFIED]**. The `GMSMapView` reference documents only the dot and the accuracy circle.
- **Build caveat**: the iOS Google provider pod (`react-native-google-maps`) is added by Expo's config plugin only when `ios.config.googleMapsApiKey` is set at prebuild (`node_modules/@expo/config-plugins/build/ios/Maps.js:66`, `:124`).
  - The local `ios/Podfile` contains no Google Maps entry, so a local iOS build from it would fall back to Apple Maps.
  - `ios/` is git-ignored (`.gitignore:44`), so EAS builds regenerate it.
  - The migration handover notes that iOS is untested (`native-maps-migration-plan.md`, "Known gaps").

### 2.4 Ring versus Google dot: desync analysis

Both sources call `updateLocationFromGPS`, and the first fix after 900 ms wins.

- **Android, if Google's layer updates every 5 s**:
  - The store, and so the ring, advances about once per second (expo fixes).
  - Google's dot advances once per 5 s.
  - Walking at 1.4 m/s, the ring can lead the dot by up to ~7 m and then the dot catches up in one jump.
- **Android, if Google's layer piggybacks at ~1 s**: both receive near-identical fused fixes, but on independent callbacks. The ring may lag the dot by up to one throttle window (~0.9 s, ~1.3 m walking).
- **iOS**:
  - Google's CoreLocation session and expo's (`distanceFilter` 1 m; `timeInterval` is ignored on iOS) are separate `CLLocationManager` instances.
  - They see the same OS fixes at similar times, so the desync should be small. The ring still steps at the throttled rate **[UNVERIFIED]**.
- **Whenever Google animates the dot and we do not**, the ring visibly "snaps" while the dot glides. That mismatch is inherent to drawing a second indicator around a native one.

The trap recorded in `location_migration.MD` ("never show two player dots") applies to the ring too. It is a second indicator bound to a different clock.

---

## 3. What Google allows

| Capability | Android Maps SDK | iOS Maps SDK | Exposed by react-native-maps 1.20.1 |
|---|---|---|---|
| Show/hide dot | `setMyLocationEnabled` | `myLocationEnabled` | `showsUserLocation` |
| Dot size / colour / icon | none (verified in the `GoogleMap` method list) | none (verified in the `GMSMapView` reference) | none; `tintColor` is Apple Maps only (per the comment `NativeMapView.tsx:57-58`) |
| Accuracy halo style | none | none | none |
| Heading arrow style or source | none; chevron when moving | none documented | none |
| Custom location source | `setLocationSource` | none | not exposed (RN Maps always installs its own `FusedLocationSource`) |
| Update rate | via the `LocationRequest` of our `LocationSource` | none | `userLocationUpdateInterval` / `userLocationFastestInterval` / `userLocationPriority`, Android only |
| Location event without the dot | no (listener tied to the layer) | no (`myLocation` nil when disabled) | no |
| Follow mode | n/a | n/a | `followsUserLocation`, Apple Maps only (`lib/MapView.d.ts:50`) |

**Verdict for ask 1**: a bigger dot and a bigger triangle are **not achievable with Google's layer**. They require our own markers.

### 3.1 Marker capabilities relevant to a custom indicator (verified in source)

| Capability | Android | iOS (Google provider) |
|---|---|---|
| Coordinate prop change | `marker.setPosition` directly, **independent of `tracksViewChanges`** (`MapMarker.java:157-163`) | `_realMarker.position = coordinate` (`AIRGoogleMapMarker.m:198-200`) |
| `rotation` prop | `marker.setRotation`, `update(false)`, **no bitmap re-snapshot** (`MapMarker.java:190-196`) | `_realMarker.rotation` (`AIRGoogleMapMarker.m:206-208`) |
| `flat` prop (rotate relative to north, with the map) | `marker.setFlat` (`MapMarker.java:198-204`) | `_realMarker.flat` (`AIRGoogleMapMarker.m:407-409`) |
| `animateMarkerToCoordinate(coord, ms)` | Native `ObjectAnimator` on `Marker.position`, linear lat/lng interpolation (`MapMarker.java:298-318`, `MapMarkerManager.java:311-321`) | **Not implemented.** `AIRGoogleMapMarkerManager.m` exports only `showCallout`, `hideCallout`, `redrawCallout`, `redraw` (`:58-111`), while JS dispatches it (`lib/MapMarker.js:70-73`). Result on device: no-op or a red-box error **[UNVERIFIED]** |
| `tracksViewChanges` cost | Tracked markers are re-snapshotted to a bitmap **every 40 ms** (`ViewChangesTracker.java:15`, `:25`; `MapMarker.java:283-295`) | GMS `tracksViewChanges` re-renders the `iconView` |
| Image marker (`image` prop) | Bitmap loaded once via Fresco and used as `BitmapDescriptor`, no view snapshot (`MapMarker.java:451-470`) | GMS `icon` |
| `MarkerAnimated` + `AnimatedRegion` | `Animated.timing/spring` with `useNativeDriver` passthrough (`lib/AnimatedRegion.js:105-127`). `coordinate` is not a style prop, so in practice it is JS-driven, one prop update per frame **[UNVERIFIED that the native driver is rejected]** | same |

**About the Android freeze in `location_migration.MD`** (custom marker plus `tracksViewChanges={false}` "froze position"):
- The native code does not support position being tied to tracking. Position goes through `setPosition` regardless (`MapMarker.java:157-163`).
- The same document lists three store-side traps from the same period. Any of them would also freeze a custom marker while Google's independently-fed dot kept moving:
  - #2, preferring `lastKnownGoodLocation`;
  - #3, the silent `Highest` watch;
  - #4, the HMR no-op guard.
- The current ring uses `tracksViewChanges` false after 750 ms and is reported to be in use. Whether it keeps moving on Android is a direct on-device test of this hypothesis (§7, Q1).
- We do **not** claim the earlier cause is known. We only say the marker code does not explain it.
- The known Android `tracksViewChanges` issue is a **blank icon** when a custom view mounts with tracking already false. `NativeMapView.tsx:40-44` and `:216-229` already handle it. Image-based markers avoid it entirely.

---

## 4. Options

| # | Option | Gives bigger dot / arrow? | Smoothness | Complexity | Risks | Platform differences |
|---|---|---|---|---|---|---|
| A | **Keep Google dot, tune it**: `userLocationUpdateInterval={1000}`, `userLocationFastestInterval={1000}`; drive the ring from Google's own event (unthrottled local state) instead of the store, or drop the ring | No (size unchanged; ring can stay as a halo) | Rate up to 1 Hz on Android; animation as Google does it | LOW | Battery: Google's layer plus the expo watch both at ~1 s (the fused provider shares fixes between clients, so the extra GPS cost should be small **[UNVERIFIED]**). Ring re-render per event | iOS rate not tunable; no heading when standing on either |
| B | **Larger static halo around Google's dot** (filled translucent disc or bigger ring) | Looks bigger, but Google's dot and chevron stay small | Same as A; the halo can still desync | LOW | Two indicators on two clocks; a filled disc hides the native dot if markers render above the My Location layer **[UNVERIFIED z-order]** | Same as A |
| C | **Custom indicator, View-based markers** (`<View>` dot plus SVG cone), snap per fix | Yes | Steps at ~1 Hz | MEDIUM | Android needs a `tracksViewChanges` window on mount and on any visual change; with rotation via the `rotation` prop the view stays static. Lose Google's halo (replace with `<Circle>`) | Same code on both |
| D | **Custom indicator, image markers + rotation + per-platform glide** (recommended) | Yes, any size | Android: native glide via `animateMarkerToCoordinate`. iOS: JS glide or ~1 Hz smoothed steps | MEDIUM-HIGH | iOS glide gap (above). The coordinate prop and the command must not fight (see §5.3). Need PNG assets @1x/2x/3x. Expo watch becomes the only feed for the map, so its robustness (HMR, foreground) matters more | Android native animation; iOS not |
| E | **D plus a patch-package iOS `animateMarkerToCoordinate`** (a `CATransaction` with duration around `GMSMarker.position`, the GMS-documented way to animate markers) | Yes | Native glide on both | HIGH | Forking a native dependency; must be re-applied on upgrades. "Ask first" item (modifying vendor code). Upstream newer react-native-maps versions may already have it **[UNVERIFIED]** | Parity |
| F | **MarkerAnimated + AnimatedRegion** for the glide | Yes | Smooth if the JS thread is free | MEDIUM | ~60 prop updates/s across the bridge or Fabric interop during each glide. With 20+ task markers on screen and a busy store this competes with the JS thread (the concern spec 003 R1 avoided). Dev builds exaggerate it | Same on both |

---

## 5. Recommended approach: concrete design (option D)

### 5.1 Data feed
1. `showsUserLocation={false}` and remove `onUserLocationChange` on the in-game map.
   - The expo watch (`services/location.ts:58-64`) becomes the map's only feed.
   - It is already started on map mount (`NativeMapView.tsx:128-131`) and re-armed on foreground (`hooks/useLocationOnForeground.ts:49-54`).
2. Keep the store throttle and gameplay rules untouched (spec 003 FR-006).
   - Add the display-only fields `heading`, `speed` and `timestamp` (spec 003 R4, `toStoreLocation` in `utils/locationUtils.ts` on branch `001_smooth_navigation`).
   - This touches the shared store: an "Ask first" item. It was already approved for spec 003 on 2026-10-19 (`plan.md`).
3. Recenter button: it uses `blueDotRef` (`NativeMapView.tsx:326`). Switch it to the displayed (smoothed) position or to the store fix.

### 5.2 Rendering (all inside `<MapView>`)

| Layer | Component | Visual | Update path |
|---|---|---|---|
| Accuracy | `<Circle center radius={accuracy}>` | fill `#007bff` @ 0.12, stroke @ 0.30 (spec 003 R7 values) | Per accepted fix (≤ 1/s). The centre jumps to the target while the dot glides. Acceptable at ≤ 1 m/s steps; alternatively update the circle at glide end |
| Heading cone | `<Marker image={cone.png} flat rotation={deg} anchor={{x:0.5,y:0.5}} tappable={false} zIndex={1}>` | Pre-rendered gradient wedge, e.g. 96–120 pt square with the apex at the centre. Optional 2–3 PNGs for widths 35/60/120° (spec 003 FR-010) | `rotation` prop ≤ 4/s (native `setRotation`, no re-snapshot) |
| Dot | `<Marker image={dot.png} anchor={{x:0.5,y:0.5}} tappable={false} zIndex={1}>` | Solid blue with a white border and shadow, at a product-chosen size (e.g. 24–28 pt versus Google's ~12 pt) | Position: glide (§5.3) |
| Task markers | unchanged, zIndex 2 | | |

Notes:
- `flat` makes the rotation geographic (relative to north), so the cone stays correct when the player rotates the map.
- The cone marker sits at the same coordinate as the dot and must glide with it. Either issue the same glide command to both markers, or render the dot and the cone in **one** image marker whose rotation turns the dot too (a round dot is rotation-invariant). One marker is simpler and cannot desync.
  - Cost: the cone width set must be baked into the image variants, and the no-heading state needs a "dot only" image. Changing `image` re-fetches a bitmap once per change, which is fine because it is rare.
- Use `image` markers rather than `<View>` children. They never enter `ViewChangesTracker` and avoid the blank-on-mount problem (§3.1).

### 5.3 Glide
- **Android**: keep the marker's `coordinate` prop fixed at the first position (or update it only on snaps), and call `markerRef.current.animateMarkerToCoordinate(target, 1000)` per smoothed fix.
  - Reason: a coordinate prop change calls `setPosition` immediately (`MapMarker.java:157-163`), which would fight the running `ObjectAnimator`.
  - On re-render the prop must stay referentially stable (memoise it) so React does not resend it.
  - The interpolation is linear in lat/lng (`MapMarker.java:298-302`), which is fine at street scale.
- **iOS**: `animateMarkerToCoordinate` is not available (§3.1). Two choices, decided on a device:
  - **(i)** Step at ~1 Hz using the *smoothed* position from the Kalman filter. Steps become small (a few metres, and none when standing, because of the `minMoveM` dead-band), which may already feel calm.
  - **(ii)** A JS `requestAnimationFrame` glide that sets `coordinate` at ~30 fps for 1 s per fix (≈ 30 prop updates/s while walking, 0 when standing).
  - Option E (a native patch) is the escalation if neither is acceptable.
- Snap rules come from spec 003 R3 (> 50 m or > 10 s gap → snap; < 1 m → no update).

### 5.4 Heading
- `watchDeviceHeading` (branch `001_smooth_navigation`, `services/location.ts:176-197`) wraps `Location.watchHeadingAsync`: `trueHeading`, falling back to `magHeading` when it is < 0.
- Android native rate is at most ~20/s, gated to > 2° change and > 50 ms apart (`expo-location/.../LocationModule.kt:571`, `:822-823`), at `SENSOR_DELAY_NORMAL` (`:552`, `:557`), with no filtering.
- Pure logic from `utils/userHeading.ts` (same branch):
  - GPS course above 1.0 m/s, compass below 0.7 m/s (hysteresis);
  - circular EMA α 0.3;
  - send only on a change > 5° and ≥ 250 ms apart;
  - accuracy → cone width;
  - screen-rotation correction (`screenRotationDeg`), because the map screen unlocks orientation (`app/index.tsx:449-452`).
- **Unwrapping**: `unwrapDeg` existed for the CSS transition in Leaflet. With native `rotation` the value is applied instantly (no tween), so unwrapping is harmless but unnecessary. Normalise to 0–360 before passing it.
- Subscribe to the compass only while the map is visible, the game is active and the app is in the foreground (spec 003 R6). `GlobalMapView` keeps the map mounted at opacity 0 (`GlobalMapView.tsx:76`, `:135`, `:191`).

### 5.5 Orchestration
- Port `utils/mapUserLocationController.ts` (branch `001_smooth_navigation`). Replace its `inject: (js) => void` dependency (WebView strings) with a render sink, for example `{ moveTo(pos, mode), setHeading(deg|null), setAccuracy(m) }`, implemented by the component with marker refs and state.
- The live gating, throttle, smoothing and heading gating stay framework-free and unit-testable as before.

### 5.6 Performance (expected; measure in a release build)

| Path | Rate | Thread / bridge |
|---|---|---|
| Store update (unchanged) | ≤ ~1/s | JS; already exists |
| Smoothing step | ≤ 1/s | JS, negligible |
| Android glide | 1 command per fix | Animation on the Android UI thread; one bridge call per fix |
| iOS glide (ii) | ~30 prop updates/s while walking | JS thread + Fabric interop; 0 when standing |
| Cone rotation | ≤ 4/s, only on > 5° change | Prop update, native `setRotation`; no bitmap work |
| Accuracy circle | ≤ 1/s | Prop update |
| Compass sensors | ~5–20 events/s native → ≤ 4/s to the map | JS event per native emission (filtered in JS) |
| Removed | Google's My Location layer and its listener; the ring's 750 ms snapshot window | |

- Re-render scope: keep the player indicator in its own memoised child component, subscribed only to its own state.
  - Then a heading tick does not rebuild `taskMarkers`.
  - Today `taskMarkers` is memoised on tasks/statuses only (`NativeMapView.tsx:378-407`).
  - `NativeMapView` itself re-renders on every `lastKnownLocation` change, because `GlobalMapView.tsx:153` passes it as a prop.
- Battery: Google's layer request goes away, and the compass is added only while the map is visible. The net effect is unknown until the field test (spec 003 R11, NFR-004).

---

## 6. Spec 003 reuse map

Implementation exists on branch **`001_smooth_navigation`** (commit `6b3ff04`, 31 files) and is **not merged** into `reactmap`.

| Spec 003 piece | File (branch `001_smooth_navigation`) | Status for native map |
|---|---|---|
| Latest-wins throttle (FR-007, R2) | `utils/throttleLatest.ts` + test | **Reusable as-is** |
| Velocity-aided accuracy-weighted Kalman, snap/glide/none decision (FR-003/004/005, R3) | `utils/userLocationSmoothing.ts` + test + fixtures | **Reusable as-is** (pure TS). Its output `mode` maps to: snap → `coordinate` prop / no animation; glide → `animateMarkerToCoordinate` (Android) or JS glide / step (iOS); none → no update |
| Tuning constants | `USER_LOCATION_DISPLAY` in `constants/gameDefaults.ts` | **Reusable**. Drop the `coneLengthPx`/`coneRotateTransitionMs` semantics (now image size and native rotation) |
| Store display fields `heading`/`speed`/`timestamp` (R4) | `utils/locationUtils.ts` `toStoreLocation`, `useGameStore.ts` diff | **Reusable as-is** |
| Heading: source hysteresis, EMA, gate, cone width, screen rotation (FR-009/010/011/017, R5) | `utils/userHeading.ts` + test | **Reusable as-is**. `unwrapDeg` is not needed for native rotation (harmless) |
| Compass wrapper | `services/location.ts` `watchDeviceHeading` | **Reusable as-is** |
| Visibility gating (FR-013/014, R6) | `mapUserLocationController.ts`, `hooks/useMapUserLocation.ts` | **Portable**. Swap the `inject` / WebView ref for a render sink and marker refs; the AppState and orientation logic carries over |
| Glide via rAF (FR-001/002, R7) | `utils/userLocationLayer.ts` (WebView JS) | **Not applicable as code**. The concept is replaced by native `animateMarkerToCoordinate` (Android) or a JS rAF glide over the `coordinate` prop (iOS). The ease-out-cubic and "restart from shown position" rules: native Android restarts from the marker's current position automatically (the `ObjectAnimator` animates from the current value); a JS glide must keep the shown position itself |
| Accuracy circle (FR-008) | in the layer JS | **Portable as concept**: `<Circle>` with the same colours |
| Cone (FR-010a): SVG wedge, pane z 450 below task markers | in the layer JS | **Portable as concept**: image marker, `flat` + `rotation`; z-order via `zIndex` (cone/dot 1 < tasks 2). Width variants become image variants |
| Stale/grey state (FR-012) | — | **Withdrawn** in spec 003 (2026-10-20); nothing to port |
| Zoom handling (pause glide during Leaflet zoom animation) | in the layer JS | **Not applicable**. Google markers are positioned in geographic space by the SDK; zoom does not displace them |
| No-follow guard (FR-015, R10) | integration test | **Applies as a rule**: location updates must never call `animateCamera` (today's code already complies, `NativeMapView.tsx:233-254`) |
| Popup distance from raw position (FR-006) | mapTemplate changes | **Applies as a rule**: `TaskMarkerCallout` gets `lastKnownLocation` (raw store fix, `NativeMapView.tsx:530`), not the smoothed display position. Keep it that way |
| `buildMapHtml`, Playwright E2E, Leaflet stub (R9) | `__tests__/e2e/…`, `__tests__/helpers/leafletStub.ts` | **Not applicable** (WebView-specific). Native E2E coverage needs a device runner (none in the repo); unit and integration tests of the controller with a fake render sink remain possible |
| Field test protocol | `quickstart.md` §4 | **Reusable** with the native build |

---

## 7. Open questions needing on-device verification

1. **Android freeze hypothesis**: does the current 28 px ring (`tracksViewChanges` false after 750 ms) keep moving while walking on Android? If yes, the earlier "custom Marker froze" was not caused by `tracksViewChanges`.
2. **Android Google dot rate**: log `onUserLocationChange` timestamps with the props omitted (as today). Is it ~1 s (piggyback) or ~5 s? Then repeat with `userLocationUpdateInterval={1000}` and `userLocationFastestInterval={1000}`.
3. **Ring/dot desync**: walking, does the ring visibly lead or lag Google's dot on Android? On iOS?
4. **Does Google's dot animate between fixes?** Android and iOS separately (slow-motion screen recording).
5. **Google's direction indicator source**: standing still and turning the phone, does the arrow rotate? (Expected: Android no, since it follows the course; iOS unknown.)
6. **iOS `animateMarkerToCoordinate`**: confirm it is a no-op or an error with `PROVIDER_GOOGLE` on 1.20.1. Check whether a newer react-native-maps release adds it (upgrade = new dependency version, "Ask first").
7. **iOS build actually uses the Google provider** (Google logo bottom-left), given the local `ios/Podfile` has no Google Maps pod.
8. **iOS glide choice**: are ~1 Hz smoothed steps acceptable, or is a JS glide needed? Measure JS FPS in a release build with 20+ task markers.
9. **Compass**: landscape sign of the rotation correction (still open from spec 003 T045); behaviour with the phone near vertical.
10. **Z-order**: does a custom marker render above Google's My Location layer (relevant only to option B)?
11. **Battery**: 1 h side-by-side, Google layer versus custom indicator plus compass.

---

## Sources

- Google Maps SDK for Android, My Location layer: https://developers.google.com/maps/documentation/android-sdk/location ("small blue dot if the device is stationary, or as a chevron if the device is moving")
- Android `GoogleMap` reference (My Location methods): https://developers.google.com/android/reference/com/google/android/gms/maps/GoogleMap
- iOS `GMSMapView` reference (`myLocationEnabled`, `myLocation`, KVO): https://developers.google.com/maps/documentation/ios-sdk/reference/objc/Classes/GMSMapView
- `LocationRequest` (deprecation of `setFastestInterval` → `setMinUpdateIntervalMillis`): https://developers.google.com/android/reference/com/google/android/gms/location/LocationRequest
- Installed sources: `node_modules/react-native-maps@1.20.1`, `node_modules/expo-location`, `node_modules/@expo/config-plugins/build/ios/Maps.js`
- Spec: `city-mission-hub/specs/003-smooth-user-location/` (spec, research R1–R11, plan, contracts); implementation on branch `001_smooth_navigation` (`6b3ff04`)
