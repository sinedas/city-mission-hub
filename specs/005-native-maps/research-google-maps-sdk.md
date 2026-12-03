# Research: Google Maps SDK version vs. the "My Location" dot look

**Context**: city-alert (Expo 54, RN 0.81, react-native-maps 1.20.1, `PROVIDER_GOOGLE`, `showsUserLocation`, `googleRenderer="LATEST"`). On Android our blue dot looks small with a thin white border. Another app on the same phone shows a bigger dot with a thick white border and a blue heading wedge. Question: would a newer Maps SDK and/or renderer give us that look without a custom marker?

**Research date**: 2026-10-26. This was research only: nothing was built, run or changed.

---

## Summary and recommendation

**A version bump is unlikely to change the dot.** Confidence is medium-high.

1. **No Google release note mentions a dot change.** None of the Android notes (18.0.0 to 20.0.0) or iOS notes (8.0.0 to 11.2.0) mention a change to the My Location dot, a "puck", a thicker border or a heading beam. The only documented dot behaviour is "a small blue dot if the device is stationary, or as a chevron if the device is moving".
2. **On Android, Google Play services draws the map, not our Gradle library.** The `play-services-maps` artifact is a thin client. The implementation, including the renderer, ships inside the Google Play services app and updates on its own. Google's renderer migration reached apps "regardless of the version of the Maps SDK for Android used". So two Maps-SDK apps on the same phone get the same renderer code. If the other app's dot looks different, it is most likely not the stock Maps SDK My Location layer. [INFERENCE from the cited docs]
3. **The wedge matches the Google Maps app's compass beam.** A compass-based heading beam is documented for the Google Maps consumer app (2016 redesign), not for the developer SDK. The SDK documents only a movement chevron, so its direction comes from GPS bearing (course), not the compass. [INFERENCE: Google does not state the source explicitly]
4. **What the other app is likely using** (Google Maps itself, the Navigation SDK, Mapbox or a custom marker) could not be confirmed. See Q5.

**Recommendation**: do not expect a `play-services-maps` or GoogleMaps iOS bump to deliver the "puck" look. If we want that look, it needs a custom marker or overlay driven by compass heading, or a different map SDK. Both are outside the "no custom marker" constraint. A bump can still be worth doing for other reasons (19.x/20.x fixes, the deprecation timeline). It is a separate decision, with risk LOW to MEDIUM on Android and MEDIUM on iOS (details below).

Before deciding, run the on-device checks in the last section. Check A tells us within minutes whether the other app is even using the Maps SDK.

---

## Verified local facts

| Fact | Verified at | Result |
|------|-------------|--------|
| Android maps dependency | `node_modules/react-native-maps/android/build.gradle:65-67` | `play-services-base` **and** `play-services-maps` both use `safeExtGet('playServicesVersion', '18.2.0')`. `play-services-location:21.0.1` is hard-coded |
| `safeExtGet` reads root `ext` | same file `:1-3` | `rootProject.ext.has(prop) ? rootProject.ext.get(prop) : fallback` |
| Renderer choice | `android/src/main/java/com/rnmaps/maps/MapManager.java:102-106` | LEGACY only if `googleRenderer === "LEGACY"`, otherwise LATEST |
| Renderer log | `android/src/main/java/com/rnmaps/maps/MapView.java:179` | `MapsInitializer.initialize(context, renderer, r -> Log.d("AirMapRenderer", r.toString()))`, called in the MapView constructor before `super.onCreate(null)` (`:180`) |
| Location feed to the dot | `MapView.java:443,653`, `FusedLocationSource.java:28-30` | react-native-maps installs its own `LocationSource` (Fused, HIGH_ACCURACY, 5 s). The dot is drawn from these `Location` objects |
| iOS Google pod | `node_modules/react-native-maps/react-native-google-maps.podspec` | `s.dependency 'GoogleMaps', '8.4.0'` (exact pin), `'Google-Maps-iOS-Utils', '5.0.0'`, platform iOS 14 |
| No own Expo plugin in 1.20.1 | `ls node_modules/react-native-maps` | No `app.plugin.js`. Expo's built-in fallback plugin (`@expo/prebuild-config/build/plugins/unversioned/react-native-maps.js`) handles only the API key and Podfile line (`pod 'react-native-google-maps'`, `@expo/config-plugins/build/ios/Maps.js:124`) |
| Expo root `ext` defaults | `expo-modules-autolinking/.../ExpoRootProjectPlugin.kt` | Sets only buildTools/minSdk(24)/compileSdk(35)/targetSdk(35)/ndk/kotlin/ksp. **No `playServicesVersion`** |
| expo-build-properties | `node_modules/expo-build-properties/build/` | Has no option for arbitrary Gradle `ext` properties (none found in plugin config) |
| Other libs reading the ext | grep over `node_modules/**/build.gradle` | Only react-native-maps reads `playServicesVersion`. Google Sign-In reads a separate `googlePlayServicesAuthVersion` |
| `android/`, `ios/` | `.gitignore:44-45` | Git-ignored (CNG), so any native change must go through a config plugin |

---

## Q1. Which Android SDK versions changed the My Location dot? What does it depend on?

**Findings**

- **No release-note entry changes the dot.** The Android SDK release notes mention the My Location layer only in old API entries: 2013 fused provider, 2015 permissions, 2017 `OnMyLocationClickListener`. Nothing mentions a dot redesign, puck, heading, bearing or beam between 18.0.0 and 20.0.0. https://developers.google.com/maps/documentation/android-sdk/release-notes
- **Android versions and notable changes**:
  - 18.0.0 (2021-10-27): new renderer opt-in.
  - 18.2.0 (2023-10-18): the upgraded renderer becomes the default.
  - 19.0.0 (2024-06-25): minSdk 21; `Renderer.LEGACY` deprecated "because we will be decommissioning the legacy map renderer".
  - 19.1.0 (2025-02-20): crosswalks and lane markings.
  - 19.2.0 (2025-04-14).
  - 20.0.0 (2026-01-31): transit layer, and the `org.apache.http.legacy` `<uses-library>` is removed from the SDK manifest.
  - 20.0.0 known issue (2026-08-07): StrictMode `IncorrectContextUseViolation`.
- **Renderer rollout is server- and device-side.**
  - "In March of 2024, Google began to automatically update all the deployed apps on a device to use the upgraded renderer… regardless of the version of the Maps SDK for Android" (release notes, 2024-03-11).
  - The renderer page says: "Since July 2025, most Android devices have been using an upgraded renderer" and "Automatic updates to the new renderer are complete for eligible apps". https://developers.google.com/maps/documentation/android-sdk/renderer
- **Why the client version barely matters for drawing.** Each Play services SDK is "a lightweight client library that interacts with a service" in the Google Play services app. "Automatic updates to Google Play services are delivered independent of carrier, OS, or OEM system image updates." https://developers.google.com/android/guides/overview
  - So the dot's appearance is decided by the device's **Google Play services version** and Google's rollout, not by our `play-services-maps` coordinate. [INFERENCE, consistent with the "regardless of SDK version" statement]
- **Heading source.** Google's docs say: "The location is indicated on the map by a small blue dot if the device is stationary, or as a chevron if the device is moving." https://developers.google.com/maps/documentation/android-sdk/location
  - A "chevron when moving" means the direction comes from movement, i.e. GPS **bearing/course**, not compass. [INFERENCE: Google does not explicitly name the source]
  - react-native-maps community reports agree. The arrow/beam shows up "only if the device is in motion" and is erratic on Android ([#3017](https://github.com/react-native-community/react-native-maps/issues/3017), [#1069](https://github.com/react-native-maps/react-native-maps/issues/1069)). These threads are community observations, not confirmed by Google.
  - The rnmapbox maintainers note the same distinction for Android in general: Android's reported heading is course ([rnmapbox/maps#1213](https://github.com/rnmapbox/maps/issues/1213)).
- **The compass beam belongs to the consumer app.** The compass-accuracy "beam" ("The wider the beam, the more likely it is that your phone's compass is temporarily uncalibrated") is documented for the **Google Maps app** (Geoawesome, 2016-09-23), not the SDK. https://geoawesome.com/google-maps-get-redesign-of-the-blue-dot-showing-your-position/
- **No API to restyle the dot** (confirmed again). The docs offer only enable/disable, the button toggle and a custom `LocationSource`.

**Answer**: No SDK version is documented as changing the dot. Any appearance change comes from Google Play services and the renderer on the device, not from the app's SDK version. The SDK's directional indicator is movement/bearing-based. A compass wedge is documented only for the Google Maps app. **[UNVERIFIED]** that the current Play-services-side renderer has not quietly restyled the dot. No source reports a change either way.

---

## Q2. Can LATEST silently fall back to LEGACY? How can we tell?

**Yes.**

- **Fallback happens.** Per the `MapsInitializer` reference: "The latest renderer may not always be returned due to various reasons, including not enough memory, unsupported Android version, or routine downtime." The callback reports "which renderer type was actually loaded". https://developers.google.com/android/reference/com/google/android/gms/maps/MapsInitializer
- **Device criteria for LATEST**: Android 5.0+, **Google Play services 21.39.14+**, Play Store enabled. "Devices not meeting these criteria continue to use the legacy renderer." (renderer page; blog https://mapsplatform.google.com/resources/blog/learn-about-our-updated-renderer-maps-sdk-android/). The 2 GB storage criterion was dropped in Feb 2024.
- **The preference is honoured once per process.** "The Maps SDK only initializes once per Application lifecycle". It must be set "before MapFragment.onCreate(Bundle) and MapView.onCreate(Bundle)".
  - react-native-maps calls it in the MapView constructor (`MapView.java:179`), before `onCreate`. If some other code initialises Maps earlier in the process, our preference is ignored. Nothing else in our dependency list does that [UNVERIFIED at runtime].
- **How to tell**: `adb logcat -s AirMapRenderer` prints `LATEST` or `LEGACY`. It is the actual loaded renderer, logged from the callback.

---

## Q3. Newest `play-services-maps`, compatibility, and how to override in Expo CNG / EAS

**Available versions** (Google Maven metadata, fetched 2026-10-26): 18.2.0, 19.0.0, 19.1.0, 19.2.0, 20.0.0, **20.1.0** (latest). 20.1.0 is on Maven but has **no entry in the release notes** [UNVERIFIED what it changes].

**Inspected POM/AAR metadata**:

| Version | AAR minSdk | Depends on | Notes |
|---|---|---|---|
| 18.2.0 | (19/21) | base 18.0.1, basement 18.0.0 | current |
| 19.0.0 | 21 | base 18.5.0, basement 18.4.0 | `LEGACY` deprecated |
| 19.2.0 | 21 | base 18.5.0, basement 18.4.0 | still declares `uses-library org.apache.http.legacy` |
| 20.0.0 | (23 per versions page) | base 18.5.0, basement 18.9.0 | `http.legacy` removed |
| 20.1.0 | **24** | base 18.5.0, basement 18.9.0 | `minCompileSdk=1`, `minAndroidGradlePluginVersion=1.0.0`, no Kotlin dependency |

- **Compatibility with our app**: Expo 54 uses minSdk 24 and compileSdk 35, which satisfies all of the above. The AARs declare no Kotlin or AGP constraint.
- **react-native-maps 1.20.1 API use**: it uses `MapsInitializer.Renderer.LEGACY`, which is deprecated (not removed) since 19.0.0. Expect a deprecation warning only [UNVERIFIED: not compiled].
- **Upstream comparison**: react-native-maps master (1.29.11) now defaults to `play-services-maps:19.1.0` / `play-services-base:18.5.0` / `play-services-location:21.3.0`. It uses separate `googlePlayServicesMapsVersion` / `googlePlayServicesBaseVersion` ext keys. https://github.com/react-native-maps/react-native-maps/blob/master/android/build.gradle

**Known problem 1: do not set `ext.playServicesVersion`.** In 1.20.1 the single `playServicesVersion` key also drives `play-services-base`, and `play-services-base` has **no 19.x/20.x release** (latest 18.11.1 on Maven). Setting `playServicesVersion = "19.2.0"` would request `play-services-base:19.2.0`, which does not exist, so the dependency fails to resolve. [Verified against Maven metadata; not built]

**Known problem 2: crash risk on legacy-renderer devices with 20.x.** Since 20.0.0 the SDK no longer declares `org.apache.http.legacy`. "Apps using the legacy renderer may hit `java.lang.NoClassDefFoundError`" unless the app manifest adds `<uses-library android:name="org.apache.http.legacy" android:required="false"/>`. "Users with Google Play Services version 25.50.34 and later will not experience this specific issue" (release notes, 2026-01-31).

**Known problem 3**: there is a StrictMode violation in 20.0.0 (Android 12+), which matters only if StrictMode `detectIncorrectContextUse` is enabled.

**Override approach for CNG/EAS**: add a direct app-level dependency. Gradle conflict resolution picks the highest requested version, so `react-native-maps`' 18.2.0 request is upgraded and `play-services-base` stays on a valid 18.x line. The snippet below is a proposal only and was not created or built.

New file `city-alert/plugins/withGoogleMapsSdkVersion.js`:

```js
const { withAppBuildGradle, withAndroidManifest, AndroidConfig } = require('@expo/config-plugins');

const MAPS_DEP = (v) => `    implementation "com.google.android.gms:play-services-maps:${v}" // withGoogleMapsSdkVersion`;

function withGoogleMapsSdkVersion(config, { version = '19.2.0' } = {}) {
  config = withAppBuildGradle(config, (cfg) => {
    if (!cfg.modResults.contents.includes('// withGoogleMapsSdkVersion')) {
      cfg.modResults.contents = cfg.modResults.contents.replace(
        /dependencies\s*\{/,
        (m) => `${m}\n${MAPS_DEP(version)}`
      );
    }
    return cfg;
  });

  // Needed only for 20.x: legacy-renderer devices with Play services < 25.50.34 can crash without it.
  if (version.startsWith('20.')) {
    config = withAndroidManifest(config, (cfg) => {
      const app = AndroidConfig.Manifest.getMainApplicationOrThrow(cfg.modResults);
      app['uses-library'] = app['uses-library'] || [];
      if (!app['uses-library'].some((l) => l.$['android:name'] === 'org.apache.http.legacy')) {
        app['uses-library'].push({ $: { 'android:name': 'org.apache.http.legacy', 'android:required': 'false' } });
      }
      return cfg;
    });
  }
  return config;
}

module.exports = withGoogleMapsSdkVersion;
```

Register it in `city-alert/app.config.js` → `plugins` array:

```js
['./plugins/withGoogleMapsSdkVersion', { version: '19.2.0' }],
```

Notes:

- **expo-build-properties** cannot do this: it has no generic `ext` option.
- **react-native-maps' own Expo plugin** exists only from 1.22+ (needs SDK 53+). It handles only API keys and has no version options. https://github.com/react-native-maps/react-native-maps/blob/master/docs/installation.md
- **Alternative**: upgrade react-native-maps itself (1.29.x defaults to 19.1.0 with separate ext keys). That is a larger change: new-arch rewrite and iOS podspec restructure.
- **Verify the result** after `expo prebuild` with `./gradlew :app:dependencies --configuration releaseRuntimeClasspath | grep play-services-maps`. It should show `18.2.0 -> 19.2.0`.
- **Adding or upgrading a dependency** is in CLAUDE.md "Ask First" (dependencies).

---

## Q4. iOS

- **What 1.20.1 pulls**: Expo's prebuild adds `pod 'react-native-google-maps'` (`@expo/config-plugins/build/ios/Maps.js:124`) when `ios.config.googleMapsApiKey` is set. That podspec pins **`GoogleMaps` 8.4.0** exactly (Feb 2024) and `Google-Maps-iOS-Utils` 5.0.0.
- **Newer iOS SDKs**:
  - 9.0.0 (2024-05-28): min iOS 15.
  - 10.0.0 (2025-05-19): min iOS 16, Xcode 16.
  - 10.8.0 (2026-01-27): Xcode 26 required.
  - 11.0.0 (2026-08-06): CocoaPods deprecated. CocoaPods is "in maintenance mode as of 8/18/2025 and we won't release more versions of CocoaPods after Q2 2026".
  - Latest: 11.2.0 (2026-09-24).
  - **No entry from 8.0.0 to 11.2.0 mentions the My Location dot, heading or bearing.** Compass button styling changed in 10.0.0. Metal has been the default renderer since 8.0.0. https://developers.google.com/maps/documentation/ios-sdk/release-notes and https://developers.google.com/maps/documentation/ios-sdk/release-notes-archive
- **Override**:
  - In 1.20.1 there is no override hook. The exact pin `'8.4.0'` would conflict with any other `GoogleMaps` version declared in the Podfile.
  - The options are: (a) patch the podspec with patch-package (currently not set up in the repo), or (b) upgrade react-native-maps. Newer versions use `pod 'react-native-maps/Google'` and honour `$RNMapsGoogleMapsVersion` / `$RNMapsGoogleMapsUtilsVersion` set in the Podfile before the pod line, with default `GoogleMaps 9.4.0` / Utils 6.1.0 on master.
  - With Expo CNG, setting those globals needs a `withPodfile`/`withDangerousMod` plugin.
  - Our deployment target is 15.1, so `GoogleMaps` 10.x (iOS 16) would require raising it.
- **Risk**: MEDIUM. Pinned podspec, `useFrameworks: 'static'` interplay, possible deployment-target bump, and no documented visual gain.

---

## Q5. Which SDK the other app uses

**Not determinable from public sources without knowing the app.** Do not speculate.

Facts that bound the question:

- **Google Maps app**: has a documented compass beam (Geoawesome 2016).
- **Navigation SDK**: has its own location indicator (chevron), separate from the Maps SDK dot ([flutter-navigation-sdk#762](https://github.com/googlemaps/flutter-navigation-sdk/issues/762)).
- **Mapbox**: its location puck supports compass ("heading") or GPS ("course") bearing modes, configurable size and image (https://docs.mapbox.com/android/maps/guides/user-location/location-on-map/).
- **Custom marker**: any app can draw this look with a custom marker.

On-device check A (below) identifies the SDK quickly.

---

## Q6. Recommendation, risk, complexity

| Option | Likely to change the dot? | Risk | Complexity |
|---|---|---|---|
| Bump `play-services-maps` to 19.2.0 via the app-level plugin | **Unlikely** (drawing comes from Play services) | LOW | LOW (one plugin, ~30 lines) |
| Bump to 20.x (incl. `uses-library` fix) | **Unlikely** | MEDIUM (legacy-renderer crash path, StrictMode issue, 20.1.0 has no release notes) | LOW |
| Upgrade react-native-maps to 1.29.x (gets 19.1.0 / iOS 9.4.0 + overridable versions) | **Unlikely** | MEDIUM-HIGH (major internal rewrite since 1.20) | HIGH |
| iOS GoogleMaps bump on 1.20.1 (patch podspec) | **Unlikely** (no release note on the dot) | MEDIUM | MEDIUM |
| Custom marker/overlay with compass heading (outside the current constraint) | Yes, full control | MEDIUM | MEDIUM |

**Bottom line**: a version bump is not a credible way to get the bigger, thick-bordered dot with a compass wedge. Treat any bump as maintenance (deprecation timeline, fixes), not as a visual fix.

---

## On-device checks (same phone)

- **A. What the other app uses.** With the other app open, run `adb shell dumpsys activity top | grep -iE "mapbox|com.google.android.gms.maps|MapView"`. Also check its view hierarchy with Android Studio Layout Inspector.
  - Mapbox classes or a plain marker view mean the comparison is not apples-to-apples.
  - An app that is just Google Maps / the Navigation SDK explains the beam.
- **B. Our renderer.** `adb logcat -s AirMapRenderer` should print `LATEST`. If it prints `LEGACY`, check Play services version (`adb shell dumpsys package com.google.android.gms | grep versionName`, needs ≥ 21.39.14) and free memory.
- **C. Play services version.** Record it. Our app and the other app share it, which is a further hint that two stock-SDK apps should draw the same dot.
- **D. Moving vs. stationary.** Walk with both apps open. The SDK documents a chevron only when moving. A wedge that rotates while you stand still and turn the phone is compass-based, so it is not the stock Maps SDK layer.
- **E. If a bump is tried anyway.** Build once with the plugin and compare screenshots at the same zoom, location and Play services version. Confirm with `gradlew :app:dependencies` that 19.2.0 (or 20.x) is actually resolved.
- **F. Accuracy circle.** With good GPS the halo is small. Compare at a similar accuracy so the halo doesn't make one dot look larger.

---

## Sources

- Maps SDK for Android release notes: https://developers.google.com/maps/documentation/android-sdk/release-notes
- Android renderer page: https://developers.google.com/maps/documentation/android-sdk/renderer
- Updated renderer blog (2023-05-03): https://mapsplatform.google.com/resources/blog/learn-about-our-updated-renderer-maps-sdk-android/
- MapsInitializer reference: https://developers.google.com/android/reference/com/google/android/gms/maps/MapsInitializer
- Location data / My Location layer: https://developers.google.com/maps/documentation/android-sdk/location
- Google Play services overview (client library vs. service): https://developers.google.com/android/guides/overview
- Android SDK versions policy: https://developers.google.com/maps/documentation/android-sdk/versions
- Google Maven metadata: https://dl.google.com/android/maven2/com/google/android/gms/play-services-maps/maven-metadata.xml and `.../play-services-base/maven-metadata.xml`
- iOS release notes: https://developers.google.com/maps/documentation/ios-sdk/release-notes and archive https://developers.google.com/maps/documentation/ios-sdk/release-notes-archive
- react-native-maps master build.gradle / podspec / installation docs: https://github.com/react-native-maps/react-native-maps
- react-native-maps issues #1069, #3017; rnmapbox/maps #1213; googlemaps/flutter-navigation-sdk #762
- Geoawesome, Google Maps app blue-dot beam (2016): https://geoawesome.com/google-maps-get-redesign-of-the-blue-dot-showing-your-position/
- Mapbox user location puck: https://docs.mapbox.com/android/maps/guides/user-location/location-on-map/
