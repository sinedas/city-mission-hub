# Research: A Custom Player Location Dot on react-native-maps (Google Provider)

**Question**: Can we build a good custom player indicator on react-native-maps that performs well? It would have a bigger dot, a compass-driven heading cone, an accuracy circle and smooth movement. What does external evidence say?

**Setup checked locally**:
- `city-alert/app.config.js:29` and `android/gradle.properties:38` set `newArchEnabled: true`.
- react-native-maps `1.20.1` with `PROVIDER_GOOGLE`, expo-location `19.0.8`, RN `0.81.5`.
- No Reanimated dependency.
- Branch `reactmap` still uses Google's dot: `showsUserLocation` and `onUserLocationChange` at 1000 ms intervals (`NativeMapView.tsx:57`, `:418-424`).

**Builds on**:
- `research-player-location.md` (called "PLA" below). PLA already covers the source-level marker capabilities, the option table A to F and the spec 003 reuse map. Those are not repeated here.
- `location_migration.MD`.
- `research-google-maps-sdk.md`.

**Method**: web research (GitHub issues and releases, Google, Apple and Android docs, blogs), plus reading the installed native sources. Nothing was built or run. **[UNVERIFIED]** marks claims not confirmed by a source or the code. **[INFERENCE]** marks our own reasoning.

**Research date**: 2026-10-26.

---

## 0. Summary and verdict

**Verdict: yes, it is feasible with high quality, but only with the narrow "native-props-only" design.** The risk is **MEDIUM** and the complexity is **MEDIUM-HIGH**. Android can reach Google-dot quality. iOS (Google provider) has one known gap, smooth gliding, which needs either a design compromise or a small native patch.

The design means:
- image markers, not React views;
- heading through the native `rotation` prop;
- gliding done natively;
- the JS thread touched at most a few times per second.

**Why yes**

1. **Every per-update property in the design is a cheap native setter in 1.20.1.** This is verified in source (PLA §3.1 and the checks below):
   - coordinate → `Marker.setPosition` / `GMSMarker.position`;
   - `rotation` → `setRotation` / `GMSMarker.rotation`;
   - `Circle` `center`/`radius` → `setCenter`/`setRadius`.
   - None of them re-snapshots a bitmap.
2. **The failures reported online are almost all about custom child views inside `<Marker>`, not image markers.** Examples: flicker, blank or red-pin markers, partial rendering, and colour changes not applied. Most of them also involve `tracksViewChanges` and the Fabric code path in 1.2x:
   - [#5613](https://github.com/react-native-maps/react-native-maps/issues/5613): custom view markers with `tracksViewChanges={false}` "blink continuously", "only when the New Architecture (Fabric) is enabled", Android only, 1.23.8.
   - [#5560](https://github.com/react-native-maps/react-native-maps/issues/5560): `tracksViewChanges` "is not mapped to the Android native code anymore since the changes for Fabric support". It was closed as not planned.
   - [#5756](https://github.com/react-native-maps/react-native-maps/issues/5756): the default red pin flashes when a child is not ready at snapshot time.
   - [#5728](https://github.com/react-native-maps/react-native-maps/issues/5728) and [#5655](https://github.com/react-native-maps/react-native-maps/issues/5655): clipped markers. #5655 was filed on 1.20.1.
   - The library README itself says: "This has performance implications, if you wish for a simpler solution go with a custom image" ([README](https://unpkg.com/react-native-maps@1.24.3/README.md)).
   - Google's iOS guide says the same: "a single frame `UIImage` is static and does not need to be re-rendered" ([iOS markers](https://developers.google.com/maps/documentation/ios-sdk/marker)).
3. **Established native SDKs do it this way.** Mapbox's `LocationPuck` and MapLibre's native user location draw a puck from 2 to 3 static images, rotated natively by heading or course, with an optional pulsing or accuracy ring ([rnmapbox LocationPuck](https://raw.githubusercontent.com/rnmapbox/maps/HEAD/docs/LocationPuck.md), [MapLibre UserLocation](https://maplibre.org/maplibre-react-native/docs/components/general/user-location)). Our design is the same structure, built from react-native-maps primitives.

**Where the risk is**

| # | Risk | Evidence | Severity |
|---|---|---|---|
| R1 | **iOS (Google) has no native marker glide.** `animateMarkerToCoordinate` is not implemented in 1.20.1, and also not on current `master` (`AIRGoogleMap/AIRGoogleMapMarker.m` sets `_realMarker.position = coordinate` directly) | Local `AIRGoogleMapMarkerManager.m:58-104` exports only callout and `redraw` methods; [master source](https://raw.githubusercontent.com/react-native-maps/react-native-maps/master/ios/AirGoogleMaps/AIRGoogleMapMarker.m) | MEDIUM |
| R2 | **1.20.1 is an Old Architecture release running under the New Architecture interop layer.** It is not the Fabric-native build | README: "Old Arch: 1.21.0 and below"; Fabric support came later ([README](https://unpkg.com/react-native-maps@1.24.3/README.md)). Expo: 1.20.x works through the interop layer and "works well for most features" ([Expo blog](https://expo.dev/blog/out-with-the-old-in-with-the-new-architecture.md)) | MEDIUM; our task markers already run this way |
| R3 | **The Android glide has two quirks** | `MapMarker.java:304-318` (see §2.3) | LOW to MEDIUM |
| R4 | **The expo-location compass on Android is raw.** It uses accelerometer plus magnetometer at `SENSOR_DELAY_NORMAL`, with no fusion, no tilt or screen remap and no filtering. Jitter and flips are expected, so the JS smoothing from spec 003 is mandatory | `LocationModule.kt:549-585` | MEDIUM (quality, not performance) |
| R5 | **The player marker is tappable on Android.** `tappable` is "Android: Not supported" (`MapMarker.d.ts:216-223`). With the default `moveOnMarkerPress`, a tap on the player marker centres the camera (`MapView.java:302-311`), and it swallows the map `onPress` that closes the task sheet | Source | LOW (UX decision) |
| R6 | **Two indicators on two clocks**, if the Google dot is ever shown together with ours | `location_migration.MD` traps; PLA §2.4 | Avoided by design: exactly one indicator |

**What "high quality" means here** (acceptance in §6):
- Android: a 60 fps glide and no blank or flashing icon.
- iOS: either 1 Hz smoothed steps (if accepted on device) or a glide (native patch, or a JS glide that passes the frame-rate gates).
- Heading responds in no more than ~300 ms and stays steady when the phone is still.
- No measurable JS frame-rate drop with 20 to 40 task markers.

---

## 1. Real-world reports (question 1)

### 1.1 Custom markers on react-native-maps (Google provider)

| Report | Version / arch | Platform | Symptom | Relevance to an image-based player marker |
|---|---|---|---|---|
| [#5613](https://github.com/react-native-maps/react-native-maps/issues/5613) | 1.23.8, Fabric | Android | Custom view marker with `tracksViewChanges={false}` blinks. 1.10/old arch was fine. Maintainer could not reproduce on the latest version; closed. Users reported mixed results on 1.24.x | Low: no child view |
| [#5560](https://github.com/react-native-maps/react-native-maps/issues/5560) | 1.24.3, Fabric | Android | Child view changes never reach the bitmap. The reporter blames missing `tracksViewChanges` mapping in the Fabric code. Workaround: `redraw()`, back in ^1.26.17. Closed "not planned" | Low; a warning against a View-based cone that changes over time |
| [#5756](https://github.com/react-native-maps/react-native-maps/issues/5756) | 1.26.x, Fabric | Android | Red default pin flashes when the child is not ready at snapshot time. Worse with churn and remounts | Low; a warning against `key` changes or remounting the player marker |
| [#5836](https://github.com/react-native-maps/react-native-maps/issues/5836) | 1.26.x, RN 0.81 | Android | Markers not rendering; downgrade to 1.15 works | A warning for any future upgrade, not for 1.20.1 |
| [#5655](https://github.com/react-native-maps/react-native-maps/issues/5655) | **1.20.1**, Expo 53 | Android | Custom markers clipped | Low: image markers take their size from the bitmap |
| [#6015](https://github.com/react-native-maps/react-native-maps/issues/6015) | recent, Fabric | Android | All overlays disappear after a bottom-tab switch (detach/attach) | Medium for us: `GlobalMapView` keeps the map mounted and hides it with opacity. Check after navigation |
| Releases 1.29.2–1.29.11 ([releases](https://github.com/react-native-maps/react-native-maps/releases), Sept 2026) | Fabric | Both | Still fixing marker icon loss on re-add (iOS), the marker container being detached (Android), icon sizing from Fabric layout and anchoring under transforms | Shows the Fabric marker path is still settling. Supports **not** upgrading only for this feature |
| [DEV: car marker with Reanimated](https://dev.to/victor_olufade_241a02b9b0/animating-custom-marker-motion-on-react-native-maps-with-reanimated-d58) | n/a | iOS | `AnimatedRegion` glide "worked perfectly on Android" but on iOS the marker "would vibrate vigorously as it moved … irrespective of whether I used the native driver or not". Moved to Reanimated shared values | Relevant to the iOS glide: JS-interpolated coordinates can jitter on iOS. Root cause not given **[UNVERIFIED]** |
| [DEV: custom user location marker with direction](https://dev.to/juhanakristian/make-custom-marker-displaying-users-location-and-direction-with-react-native-maps-on-ios-1o95) | n/a | iOS (Apple Maps) / Android | "On Android rotation works just by adding the `rotation` prop". The iOS workaround (a View transform minus camera heading) was needed because **Apple Maps** does not support `rotation` | With `PROVIDER_GOOGLE` on iOS, `rotation` and `flat` are supported ("iOS: Google Maps only", `MapMarker.d.ts`), so we do not need that workaround |

**The Android freeze in `location_migration.MD`**:
- No external report ties *position* updates to `tracksViewChanges`. All reports are about the icon bitmap.
- This agrees with PLA §3.1: position is `setPosition`, independent of tracking. The earlier freeze remains most likely a store or watch problem **[INFERENCE]**.

### 1.2 Memory and battery

- **Memory**: no external measurements were found.
  - Source: Android image markers share one bitmap per image URI through `AirMapMarkerSharedIcon` (`MapMarker.java:321-381`).
  - View markers allocate a new bitmap per snapshot (`createDrawable`), every 40 ms while tracking (PLA).
  - So an image-based player marker costs a few small bitmaps once **[INFERENCE from source]**.
- **Battery**: no numbers specific to react-native-maps were found.
  - The GPS request (already present at ~1 Hz High) dominates.
  - The compass adds two low-rate sensors only while the map is visible.
  - Removing Google's My Location layer removes its `FusedLocationSource` request, which is a second client of the fused provider.
  - Net effect: plausibly neutral to slightly positive **[UNVERIFIED; measure, §6]**.

### 1.3 Old versus New Architecture in 1.20.x

- 1.20.1 has no codegen view components. `lib/MapMarkerNativeComponent.js` defines only `codegenNativeCommands`, and views come from `requireNativeComponent` (`decorateMapComponent.js:32-58`).
  - On RN 0.81 with `newArchEnabled`, it therefore runs through the **legacy interop layer**.
  - Commands still reach the legacy `receiveCommand(String…)` (`MapMarkerManager.java:295-327`), including `animateMarkerToCoordinate` on Android.
- `setCoordinates` is declared in JS (`MapMarkerNativeComponent.js`) but **not handled** by Android `receiveCommand` or the iOS manager in 1.20.1. Do not use it.
- Under interop every prop change is a React commit, then a Fabric diff, then the interop prop setter on the UI thread.
  - The per-update cost is small for one marker. It is not free at 30–60 Hz.
  - No measurement of interop prop-update cost for map markers was found **[UNVERIFIED]**.

---

## 2. Techniques and their costs (question 2)

### 2.1 `image`/`icon` prop versus child view

| Technique | Android (1.20.1) | iOS Google (1.20.1) | Verdict |
|---|---|---|---|
| Child `<View>`/SVG | Snapshot to a bitmap; needs a `tracksViewChanges` window; the Fabric issues above | `GMSMarker.iconView`; "redrawn every frame" while `tracksViewChanges` is YES ([GMSMarker](https://developers.google.com/maps/documentation/ios-sdk/reference/objc/Classes/GMSMarker)) | **Avoid** for the player |
| `image` prop | Shared `BitmapDescriptor`. Release builds: drawable decoded synchronously (`MapMarker.java:366-379`). Dev: Fresco from Metro | **Still view-based.** `setImageSrc` inserts a `UIImageView` into `iconView` (`AIRGoogleMapMarker.m:251-316`), and `tracksViewChanges` defaults to YES (`:40`) | OK on Android. On iOS it carries the iconView cost |
| `icon` prop | Not applicable (`icon` → `image` path) | Sets **`GMSMarker.icon` = `UIImage`** (`AIRGoogleMapMarker.m:319-351`): a static bitmap with no view re-rendering. Documented "iOS: Google Maps only" (`MapMarker.d.ts:95-101`) | **Use `icon` on iOS** and `image` on Android (or `icon` on both if the Android path resolves the same way **[UNVERIFIED]**) |

The `icon` versus `image` split on iOS is new; PLA did not cover it. With the `image` prop on iOS Google, the "image marker" is really a view marker that GMS redraws every frame unless `tracksViewChanges={false}`. If `image` is used, set `tracksViewChanges={false}` on iOS after load.

Image assets:
- Supply `@2x`/`@3x` PNGs.
- The README warns that inline binary data "will not scale good with the different screen sizes".
- Release Android takes density buckets from RN asset packaging **[INFERENCE]**.

### 2.2 Heading: `rotation` + `flat` + `anchor`

- `rotation` maps to `Marker.setRotation` and `GMSMarker.rotation` (both native, no re-snapshot; PLA).
- `flat` makes the rotation relative to north. Google: "Flat markers rotate when the map is rotated, and change perspective when the map is tilted" ([iOS markers](https://developers.google.com/maps/documentation/ios-sdk/marker)).
  - With `flat`, we do **not** subtract the camera heading. That subtraction was only needed for Apple Maps (DEV article).
- `anchor={{x:0.5,y:0.5}}` makes it rotate about the dot centre.
  - The image must be square, with the dot exactly at the centre and the cone pointing up (0° = north).
- GMS docs list `rotation` and `position` as "Animated", meaning animatable through `GMSMarkerLayer` (below).
  - A plain set is immediate on both platforms **[INFERENCE; not documented as an implicit animation]**.
  - So 5° steps at 4 Hz will look slightly steppy. Tune on device (§5.3).

### 2.3 Position glide options

| Option | Thread | Bridge traffic per fix | Evidence / caveats |
|---|---|---|---|
| **Android `animateMarkerToCoordinate`** | Android UI thread, `ObjectAnimator` on `Marker.position` | 1 command | Source `MapMarker.java:304-318`; the same pattern as standard Android Google Maps samples ([Xamarin `ObjectAnimator` on marker position](https://devblogs.microsoft.com/xamarin/?p=5463), [B4X ValueAnimator](https://www.b4x.com/android/forum/posts/800050/)). Quirks below |
| `MarkerAnimated` + `AnimatedRegion` | JS (`coordinate` is not a native-driver style prop) | ~60 prop updates/s during the glide | README caveat: "Since android needs to render its marker views as a bitmap, the animations APIs may not be [compatible]"; the DEV report of iOS vibration. Not recommended |
| Reanimated `useAnimatedProps` on `coordinate` | UI-thread worklet, but the prop is non-layout on a legacy-interop component; whether it bypasses the JS commit is **[UNVERIFIED]** | depends | New dependency ("Ask first"); the DEV author reports success. Not recommended for now |
| JS rAF glide via `setState` (30 fps × 1 s) | JS thread + interop prop set | ~30/s while walking, 0 when standing | Works on both. Competes with JS work **[INFERENCE]**. Must pass the §6 gates |
| **iOS native patch** (patch-package): add `animateToCoordinate` to `AIRGoogleMapMarker` using a `CABasicAnimation` on `marker.layer` keyPaths `latitude`/`longitude` | iOS main thread / GMS renderer | 1 command | `GMSMarkerLayer` documents `latitude`, `longitude` and `rotation` as animatable ([GMSMarkerLayer](https://developers.google.com/maps/documentation/ios-sdk/reference/objc/Classes/GMSMarkerLayer)). It also warns that animations of "default" CALayer properties have no effect. A Google issue requests a built-in animated setter ([issuetracker 35823215](https://issuetracker.google.com/issues/35823215)). Vendor-code patch, so "Ask first" |
| Smoothed 1 Hz steps (no glide) | none | 1 prop update | Cheapest. Acceptable only if the Kalman output steps are small (spec 003 `minMoveM` 1 m, ~1.4 m/s walking). Decide on device |

**Android `animateToCoodinate` quirks** (from source; not reported externally):
1. **It does not cancel a running animator.** Every call creates a new `ObjectAnimator`, and auto-cancel is not set. If a new fix arrives before the previous glide ends, two animators write `position`, which causes jitter **[INFERENCE from Android `ObjectAnimator` semantics]**.
   - Mitigation: make the glide duration shorter than the minimum fix spacing. The store throttle is ≥ 900 ms, so use ~800 ms. Or drop or coalesce fixes while a glide is running.
2. **The Java field `position` is not updated by the animator**, and `fillMarkerOptions` re-uses it (`:476`) whenever the marker is re-added. That happens on map re-attach, the [#6015](https://github.com/react-native-maps/react-native-maps/issues/6015)-type detach, and `onHostResume` re-creation **[UNVERIFIED that re-add happens there]**.
   - Mitigation: after each glide ends (a timer of glide duration plus a margin), set the memoised `coordinate` prop to the target. That is one extra prop set per fix and is harmless, because `setPosition` is called with the same value.
3. The interpolation is linear in lat/lng. That is fine at street scale.
4. `ObjectAnimator` follows the system "Animator duration scale". With "Remove animations" or some battery savers the glide becomes an instant jump. This is cosmetic, not a bug **[INFERENCE]**.

### 2.4 Circle updates

- `Circle` `center`/`radius` → `circle.setCenter`/`setRadius` (`MapCircle.java:26-36`). Cheap.
- The cost is the React commit, not the native work.
- **Update rule**: update when accuracy changes by more than 2 m **or** the glide finishes. Do not update every frame. During a glide the circle centre lags the dot by at most one step. This is acceptable because the circle is a translucent uncertainty area **[INFERENCE]**.

### 2.5 `tracksViewChanges`, `key` and remount pitfalls (consolidated)

- An image marker has no children, so `tracksViewChanges` is irrelevant on Android (no `hasCustomMarkerView`).
  - On iOS with the `image` prop it matters (§2.1). With `icon` it does not ("Has no effect if iconView is nil").
- **Never change the player marker's `key`**, and never conditionally unmount and remount it on fix or heading changes. Remount churn is what triggers [#5756](https://github.com/react-native-maps/react-native-maps/issues/5756)-class flashes and resets the native animator.
  - Toggle visibility with `opacity` instead, which is a supported native setter (`setOpacity`).
- Keep `coordinate` referentially stable (memoised) so re-renders do not resend it during an Android glide (PLA §5.3).
- Keep the player in its own `memo` component, so a heading tick does not rebuild `taskMarkers` (PLA §5.6).

---

## 3. Compass heading (question 3)

### 3.1 What `watchHeadingAsync` actually does (expo-location 19.0.8, verified in source)

| Aspect | Android (`LocationModule.kt`) | iOS (`DeviceHeadingStreamer.swift`, `LocationModule.swift:100-110`) |
|---|---|---|
| Sensor | `TYPE_MAGNETIC_FIELD` + `TYPE_ACCELEROMETER` → `getRotationMatrix` → `getOrientation` (`:549-566`). **Not** `TYPE_ROTATION_VECTOR`, no gyroscope | `CLLocationManager.startUpdatingHeading()` (CoreLocation, fused by iOS) |
| Rate | `SENSOR_DELAY_NORMAL` (nominally 200 ms per sensor). Each sensor callback may emit if the change is > ~2° (`DEGREE_DELTA` 0.0355 rad) **and** > 50 ms since the last emit (`:571`, `:822-823`). Expected ≤ ~10 events/s, hard cap 20/s **[rate INFERENCE]** | `headingFilter` not set, so the CoreLocation default applies (commonly 1°) **[UNVERIFIED default]** |
| Filtering | None. The raw `event.values` array is stored by reference (`:843-846`); Android documents that event objects may be reused by the framework **[INFERENCE: possible sample corruption]** | iOS-internal |
| Tilt / screen | No `remapCoordinateSystem`. The azimuth assumes portrait and becomes unstable as the phone approaches vertical (standard `getOrientation` gimbal behaviour **[INFERENCE]**) | `headingOrientation` not set (default portrait) |
| `trueHeading` | Magnetic plus `GeomagneticField` declination from the last known location (`:517-546`) | `CLHeading.trueHeading`; Apple returns negative when invalid |
| `accuracy` | Android sensor accuracy constant 0–3 (`onAccuracyChanged`, `:851-853`) | `headingAccuracy` in degrees normalised to 0–3 (`LocationUtils.swift:9-20`: > 50° or < 0 → 0; > 35 → 1; > 20 → 2; else 3) |

External guidance:
- **Android**: "In most cases, using these [rotation vector] sensors is a better choice than using the accelerometer and geomagnetic field sensor" ([Android motion sensors](https://developer.android.com/guide/topics/sensors/sensors_position)).
- Google's **Fused Orientation Provider** (play-services-location ≥ 21.2.0) fuses the accelerometer, gyroscope and magnetometer. It compensates for gyro bias and hard-iron offset, and "provides the device's heading and accuracy". Updates are foreground only, and Google advises the "longest update period" for power ([Android Developers Blog, 2024-03](https://android-developers.googleblog.com/2024/03/introducing-fused-orientation-provider-api.html)).
  - Using it needs a custom Expo native module plus a play-services-location bump. react-native-maps hard-codes 21.0.1 (`research-google-maps-sdk.md`).
  - That is a new dependency and native code: escalation path only.
- **Google Maps app (UX benchmark)**: the beam width shows compass accuracy. A wide beam means calibrate with a figure-8 ([9to5Google](https://9to5google.com/2016/09/20/google-maps-direction-beam-calibrate/), [Inquirer](https://technology.inquirer.net/52625/google-maps-update-beam-users-towards-the-right-direction/amp)). Spec 003 `coneWidthDeg` (accuracy 3 → 35° … 0 → 180°) already mirrors this.

### 3.2 Recommended heading pipeline (reuses spec 003 `utils/userHeading.ts`, branch `001_smooth_navigation`)

1. **Source**: `trueHeading`, falling back to `magHeading` when < 0.
   - GPS course when speed > 1.0 m/s; compass when speed < 0.7 m/s (hysteresis already in spec 003).
2. **Screen-rotation correction** (`screenRotationDeg`), because expo does not remap. The landscape sign is still open (spec 003 T045).
3. **Circular EMA** on unit vectors (α 0.3). This handles the 359°→0° wrap without an unwrap step.
4. **Emit gate** to the map: Δ > 5° **and** ≥ 250 ms since the last emit (≤ 4 Hz). Normalise to [0, 360) for `rotation`.
5. **Accuracy → cone image variant** (35/60/120/180°). Swap the image only when the bucket changes, with hysteresis, because an image change is a bitmap swap.
6. **Lifecycle**: subscribe only while the map is visible, a game is active and the app is in the foreground. `GlobalMapView` keeps the map mounted at opacity 0, so visibility must be gated explicitly (spec 003 R6).
7. **Bridge budget**: native emits up to ~10/s on Android. JS filtering costs a few microseconds per event. The React commit happens only at ≤ 4 Hz **[INFERENCE]**.
   - An older Expo report of `watchHeadingAsync` "stalling the JS thread" on iOS ([Lightrun mirror](https://lightrun.com/answers/expo-expo-locationwatchheadingasync-stalls-the-js-thread)) was about calling `setState` on every event. That is the reason for step 4.

**Device phone-tilt behaviour** (phone held upright while walking) is a known weakness of the accelerometer-plus-magnetometer approach on Android. If field tests show flips, the options in order are:
- (a) freeze the cone when pitch is > ~60° **[needs pitch data; not exposed by expo → UNVERIFIED feasibility]**;
- (b) widen the cone;
- (c) escalate to a Fused Orientation Provider module.

---

## 4. Established apps and libraries (question 4)

| Library / product | How the user location is drawn | Custom size / heading | Notes |
|---|---|---|---|
| Google Maps SDK My Location layer (current) | Native, from the `LocationSource` | No size or style API; chevron by course when moving | PLA §3; `research-google-maps-sdk.md` |
| Google Maps app | Native puck with a compass beam; beam width = accuracy | n/a | The UX benchmark, not an SDK feature |
| **@rnmapbox/maps `LocationPuck`** | Native puck: `topImage`/`bearingImage`/`shadowImage`, `puckBearing: 'heading' \| 'course'`, `scale` (zoom expression), `pulsing { radius: 'accuracy' }` ([docs](https://raw.githubusercontent.com/rnmapbox/maps/HEAD/docs/LocationPuck.md)) | **Yes, all native, zero JS per frame** | Exactly the feature asked for. Costs: a different map SDK, different tiles and styling (Mapbox Studio), Mapbox pricing and token, and a rewrite of all map code |
| **MapLibre RN `UserLocation` / `NativeUserLocation`** | `renderMode: 'native'`, `androidRenderMode: 'compass'` (heading triangle), iOS `showsUserHeadingIndicator` ([docs](https://maplibre.org/maplibre-react-native/docs/components/general/native-user-location)) | Native compass mode; limited styling | Open source; needs a tile provider; same rewrite cost |
| expo-maps (SDK 54) | Google Maps on Android, **Apple Maps on iOS** ([Expo docs](https://docs.expo.dev/versions/v54.0.0/sdk/maps/)) | No documented custom user-location styling | Alpha line; loses Google on iOS. Not suitable |
| react-native-google-maps-plus ([GitHub](https://github.com/pinpong/react-native-google-maps-plus)) | Google SDK wrapper (Nitro, inferred from `nitro.json`) | Not documented | Recommended in #5560 for SVG markers; requires RN ≥ 0.82; 75 stars. Too young |
| Google Navigation SDK | Navigation puck for turn-by-turn | Navigation-specific | Different product and licence; not for free exploration |

**Is switching worth considering?** Note only; we are not switching now.
- Mapbox and MapLibre are the only RN options found with a **native** heading puck. That removes all JS and bridge work for the indicator, and the iOS glide gap with it.
- The trade-off is a **HIGH**-complexity migration of the whole map:
  - task markers, callouts, mission circle and camera logic;
  - new tile styling, plus pricing (Mapbox) or tile hosting (MapLibre);
  - a new dependency ("Ask first").
- It is only justified if the react-native-maps custom puck fails the §6 gates on iOS **and** the native patch is rejected **[INFERENCE]**.

---

## 5. Recommended design for us (question 5)

Same structure as PLA option D, refined with the findings above.

### 5.1 Components (one memoised `PlayerIndicator` inside `<MapView>`)

| Layer | Implementation | Runtime-changing props | Rate |
|---|---|---|---|
| Accuracy | `<Circle center radius fillColor strokeColor zIndex={0}>` | `center`, `radius` | On accuracy change > 2 m or at glide end; ≤ 1 Hz |
| Dot + cone | **One** marker: Android `image={...}`, iOS `icon={...}`; `flat`, `anchor={{x:0.5,y:0.5}}`, `zIndex={1}` (tasks are 2), **no children**, stable `key` | `rotation` (≤ 4 Hz); image variant (rare: heading on/off, accuracy bucket); `coordinate` (snap and glide-end only) | — |
| Glide | Android: `ref.animateMarkerToCoordinate(target, 800)` per accepted smoothed fix. iOS: option per §5.4 | — | ≤ 1 per fix |
| Google dot | `showsUserLocation={false}`, `onUserLocationChange` removed | — | — |

- **One marker for the dot and cone**: it cannot desync, and a round dot is rotation-invariant (PLA §5.2).
- **Image set**: `dot`, `dot+cone35`, `dot+cone60`, `dot+cone120`, `dot+cone180`, each @1x/@2x/@3x. Square canvas, dot centred, cone pointing up.
- **Taps (R5)**: on Android the marker is tappable and `moveOnMarkerPress` defaults to true, so a tap on the player centres the camera. Either accept that (it reads as "centre on me") or pass `onPress` and set `moveOnMarkerPress={false}` on the map. The second also changes task-marker taps, so it is a product decision.
  - Keep the cone's transparent margin small, because it enlarges the tap target.

### 5.2 Data path and budgets

| Stream | Source | Native rate | Into React | Notes |
|---|---|---|---|---|
| Position | expo `watchPositionAsync` (High, `timeInterval` 900, `distanceInterval` 1) | ~1 Hz | Store (≤ 1/900 ms, unchanged) → Kalman smoothing → `none` / `glide` / `snap` | Gameplay keeps using the raw store fix (spec 003 FR-006) |
| Glide | Android native animator | 60 fps on the UI thread | 0 per frame | 800 ms < fix spacing (§2.3, quirk 1) |
| Heading | `watchHeadingAsync` | ≤ ~10/s Android | ≤ 4 Hz `rotation` | Gate Δ5° / 250 ms; tune between 3° and 8 Hz on device |
| Accuracy | Same fix | ~1 Hz | ≤ 1 Hz, usually less | — |

**Total React commits for the indicator**: about 5 per second while walking and turning, and about 0 when standing still (dead-band plus heading gate). Today `NativeMapView` already re-renders on every `lastKnownLocation`. The player component must not widen that.

### 5.3 Platform split

- **Android**: native glide plus native rotation. This is the "Google quality" path.
- **iOS (Google)**: start with **(i) smoothed 1 Hz steps** with no extra cost. If the device review rejects them, use **(ii) a JS glide at 30 fps**, but only if it passes the §6 gates. If (ii) fails, use **(iii) a patch-package native glide through `GMSMarkerLayer` animations** ("Ask first": vendor modification).

### 5.4 Fallback switch

- Add a feature flag `PLAYER_INDICATOR: 'google' | 'custom'`, for example in `constants/gameDefaults.ts`, with an optional remote override.
- `'google'` restores exactly today's wiring: `showsUserLocation`, `onUserLocationChange` and no custom marker.
- The two modes are mutually exclusive. Never render both (`location_migration.MD` rule).
- The compass is subscribed only in `'custom'` mode.

### 5.5 Out of scope / not recommended now

- Upgrading react-native-maps to 1.26+/1.29.x (Fabric-native) only for this feature: many marker regressions are still being fixed ([releases](https://github.com/react-native-maps/react-native-maps/releases)).
- Reanimated or a Fused Orientation Provider module (new dependencies).
- Switching map SDK.

---

## 6. Performance validation plan and acceptance criteria

**Build**: an EAS **release** (or preview) build. Dev builds exaggerate JS cost. Use one mid-range Android device (plus one low-end if available) and one iPhone. Use a mission with 30 to 40 task markers on screen.

| # | Measurement | Tool | Scenario | Acceptance |
|---|---|---|---|---|
| P1 | JS and UI frame rate | RN Perf Monitor (dev menu on a release-profile build or `react-native-performance`), Flipper/Expo Dev Tools | 5 min walk; also standing while rotating the phone | JS FPS ≥ 55 median, no drop > 10 fps longer than 1 s that is caused by the indicator (compare with flag `'google'`) |
| P2 | Android rendering | Developer options → Profile HWUI rendering (bars), `adb shell dumpsys gfxinfo <pkg> framestats` | Walk while panning the map | Janky frames ≤ baseline + 2 percentage points; no sustained bars over 16 ms during the glide |
| P3 | iOS rendering | Xcode Instruments: Core Animation FPS, Time Profiler (main thread) | Same as P1 | ≥ 55 fps while panning; indicator code < 5 % of main-thread time |
| P4 | Bridge / commit rate | Temporary counters (dev log) of renders of `PlayerIndicator` and commands per second | Walk and turn | ≤ 6 commits/s walking, ≤ 1/s standing still (option (ii) on iOS: ≤ 35/s only during a glide) |
| P5 | Glide smoothness | 240 fps slow-motion screen or camera recording | Walk at a steady pace | Android: no visible stop-start between fixes and no backward jitter (checks quirk 1). iOS: product sign-off on (i) or (ii) |
| P6 | Heading quality | Stand, rotate 360° slowly and then quickly; hold the phone upright; near a metal object | — | Latency ≤ 300 ms to settle; still jitter ≤ ±5° visible; no 180° flips in portrait at normal hand pitch; the cone widens when accuracy drops |
| P7 | Robustness | Tab switch, background/foreground, HMR (dev), map hidden with opacity 0 | — | The indicator never disappears, blanks or flashes the default pin (#5756, #6015 classes); the compass stops when hidden (check with logs) |
| P8 | Battery | Android Battery Historian / `dumpsys batterystats`; iOS Xcode Energy gauge | 60 min side by side, `'google'` versus `'custom'`, same route, screen on | `'custom'` uses ≤ 5 % more battery than `'google'` (target: equal or less) |
| P9 | Memory | Android Studio profiler; Xcode memory gauge | 30 min session | No growth trend from the indicator; bitmap count stable |
| P10 | Gameplay parity | Existing task distance / start-threshold logs | Walk to a task | Task distance logic still uses the raw store fix and is unchanged |

**Go / no-go**:
- **Go** if P1–P7 pass on Android, and on iOS with option (i) or (ii).
- If iOS fails with (ii) and (i) is rejected, escalate to option (iii) through "Ask first".
- If P6 fails on Android (tilt flips), keep the design and escalate the heading source separately (FOP module).
- Keep flag `'google'` as the default until P1–P9 pass.

---

## 7. Verdict, risk and complexity (question 6)

| Item | Assessment |
|---|---|
| Feasible with high quality? | **Yes on Android. Yes on iOS with a caveat**: no native glide in react-native-maps (any version checked), so smoothed steps, a JS glide or a native patch |
| Overall risk | **MEDIUM**. Drivers: the iOS glide (R1), the 1.20.1 interop path (R2), the raw Android compass quality (R4). Performance risk itself is **LOW-MEDIUM** if the design stays native-props-only |
| Complexity | **MEDIUM-HIGH**: spec 003 logic is reused; new marker assets; platform split; fallback flag; device validation. **HIGH** if the iOS native patch or a heading native module becomes necessary |
| What would make it LOW quality | View/SVG children in the player marker; JS-animating `coordinate` at 60 Hz on both platforms; an unthrottled heading `setState`; remounting or re-keying the marker; showing Google's dot at the same time |

### Evidence versus inference

- **Evidence** (sources or code): every item in the §1 table; the §2.1 setter paths; the iOS `image` vs `icon` difference; the missing iOS animate command; the Android animator without cancel; the expo-location sensor implementation; the Mapbox and MapLibre native pucks; the FOP capabilities.
- **Inference**: the cost of interop prop updates; that an image player marker is immune to the Fabric view-marker bugs; the battery effect; the "Animated" GMS properties not animating implicitly; the Android heading event rate; the `event.values` reuse effect.
- **[UNVERIFIED]**: the iOS default `headingFilter`; whether Reanimated `animatedProps` avoid JS commits on interop components; marker re-add on resume; tilt-freeze feasibility.

---

## Sources

**react-native-maps**:
- README (compatibility, custom-view performance, animation caveat): https://unpkg.com/react-native-maps@1.24.3/README.md
- Releases 1.29.x: https://github.com/react-native-maps/react-native-maps/releases
- Issues: [#5613](https://github.com/react-native-maps/react-native-maps/issues/5613), [#5560](https://github.com/react-native-maps/react-native-maps/issues/5560), [#5756](https://github.com/react-native-maps/react-native-maps/issues/5756), [#5836](https://github.com/react-native-maps/react-native-maps/issues/5836), [#5728](https://github.com/react-native-maps/react-native-maps/issues/5728), [#5655](https://github.com/react-native-maps/react-native-maps/issues/5655), [#6015](https://github.com/react-native-maps/react-native-maps/issues/6015), [#3339](https://github.com/react-native-community/react-native-maps/issues/3339)
- iOS Google marker on master: https://raw.githubusercontent.com/react-native-maps/react-native-maps/master/ios/AirGoogleMaps/AIRGoogleMapMarker.m

**Expo**:
- New Architecture and interop for maps: https://expo.dev/blog/out-with-the-old-in-with-the-new-architecture.md
- expo-maps SDK 54: https://docs.expo.dev/versions/v54.0.0/sdk/maps/

**Google**:
- GMSMarker: https://developers.google.com/maps/documentation/ios-sdk/reference/objc/Classes/GMSMarker
- GMSMarkerLayer: https://developers.google.com/maps/documentation/ios-sdk/reference/objc/Classes/GMSMarkerLayer
- iOS markers guide: https://developers.google.com/maps/documentation/ios-sdk/marker
- Issue tracker, animated setter request: https://issuetracker.google.com/issues/35823215
- Fused Orientation Provider: https://android-developers.googleblog.com/2024/03/introducing-fused-orientation-provider-api.html
- Android position sensors: https://developer.android.com/guide/topics/sensors/sensors_position

**Community**:
- https://dev.to/juhanakristian/make-custom-marker-displaying-users-location-and-direction-with-react-native-maps-on-ios-1o95
- https://dev.to/victor_olufade_241a02b9b0/animating-custom-marker-motion-on-react-native-maps-with-reanimated-d58
- https://www.b4x.com/android/forum/posts/800050/
- https://devblogs.microsoft.com/xamarin/?p=5463
- https://lightrun.com/answers/expo-expo-locationwatchheadingasync-stalls-the-js-thread

**Other SDKs**:
- rnmapbox LocationPuck: https://raw.githubusercontent.com/rnmapbox/maps/HEAD/docs/LocationPuck.md
- MapLibre RN NativeUserLocation: https://maplibre.org/maplibre-react-native/docs/components/general/native-user-location
- react-native-google-maps-plus: https://github.com/pinpong/react-native-google-maps-plus

**Google Maps beam UX**:
- https://9to5google.com/2016/09/20/google-maps-direction-beam-calibrate/
- https://technology.inquirer.net/52625/google-maps-update-beam-users-towards-the-right-direction/amp

**Local sources**:
- `node_modules/react-native-maps@1.20.1`: `android/.../MapMarker.java`, `MapMarkerManager.java`, `MapView.java`, `MapCircle.java`; `ios/AirGoogleMaps/AIRGoogleMapMarker.m`, `AIRGoogleMapMarkerManager.m`; `lib/MapMarker.{js,d.ts}`, `MapMarkerNativeComponent.js`, `MapOverlay.d.ts`
- `node_modules/expo-location@19.0.8`: `android/.../LocationModule.kt`; `ios/Providers/DeviceHeadingStreamer.swift`, `ios/LocationUtils.swift`
- Branch `001_smooth_navigation`: `constants/gameDefaults.ts` `USER_LOCATION_DISPLAY`

---

## 8. As implemented: movement smoothness (2026-10-27)

First Android device test: the cone follows the compass when turning on the spot, and seemed to
follow the walking direction (unconfirmed). Movement looks smooth with minimal steps.

**Pipeline now** (`components/PlayerIndicator.tsx`, `utils/playerIndicatorController.ts`):
1. **Fixes**: expo-location `watchPositionAsync` (High, `timeInterval` 900 ms, `distanceInterval` 1 m); the store accepts at most one per 900 ms.
2. **Smoothing** (spec 003 Kalman filter, `USER_LOCATION_DISPLAY`): accuracy-weighted; predicts along GPS speed and course while walking; display moves under 1 m (`minMoveM`) are dropped, so a standing dot keeps still; a jump over 50 m or a gap over 10 s snaps.
3. **Animation (Android)**: one native `animateMarkerToCoordinate` per accepted fix, a straight glide of **800 ms** (`glideMs`). iOS: smoothed steps (no native glide in react-native-maps 1.20.1).
4. **Accuracy circle**: centre and radius set when the glide ends.

**Likely sources of the remaining minimal steps**:
- **Pause between glides**: the glide lasts 800 ms, fixes come every ~1000 ms or more, so the dot stands ≥ 0.2 s each second. 800 ms is deliberate: the Android animator does not cancel a running glide, and overlapping glides jitter (§2.3 quirk 1).
- **Accuracy circle**: updated at glide end, so it lags the dot and then jumps.
- **Speed changes**: each glide is linear at constant speed, so speeding up or slowing down shows as steps.

**Possible improvements** (settings and small code changes):

| Change | Effect | Risk |
|---|---|---|
| `glideMs` 800 → ~950 | shorter pause between glides | a fix arriving early overlaps two glides → jitter |
| Glide duration from the measured fix interval (e.g. 90 % of it) | steadier movement | a little more logic |
| Update the accuracy circle when the glide starts, not when it ends | circle no longer jumps | small |

Recommended: the last two rows. Not done yet (backlog 6e).
