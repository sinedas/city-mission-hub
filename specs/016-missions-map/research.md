# 016 Missions map – research (proof of concept)

**Status**: Done (product owner, 2026-12-08). In `prod2`: map `c456a3c`, iOS fixes `ef4792a` (version 1.0.64); iOS device check OK 2026-12-04. (status updated 2026-12-08)

Built (city-alert):
- (2026-12-01 later) flags (44 dp) stand at the mission centre (`location`); group circles are 88 dp; an area shows once wider than a group circle (> 88 dp)
- Areas or groups, never both on one screen: once any mission on screen has an area wider than a group circle, every mission on screen shows as area + flag; otherwise numbers and flags only. Only missions on the visible part decide. In the areas view each flag stays at its own centre (flags may overlap; smaller area's flag on top); only missions < 50 m apart are drawn side by side. Vilnius: numbers up to zoom 10, areas from 11 (Sovietai 4.5 km)
- `utils/missionClusters.ts` – `view(bbox, zoom)`: mission areas (game circle `location` + `initialDiameter`, shown once wider than a group circle, drawn as a 64-point polygon since native circles are not tappable; larger below), flags, `supercluster` groups of the other flags, side-by-side row for one spot (west to east); `mapMissionsFor` (geo, language, build); tests `__tests__/unit/utils/missionClusters.test.ts`
- `utils/missionMapMarkers.ts` (colour names blue/pink/violet/green/orange/red, area style) + PNGs `assets/images/markers/mission-<colour>`, `cluster-*` (`npm run markers:generate`), table `utils/missionMapMarkerImages.ts`; test `missionMapMarkers.test.ts`
- `components/MissionMapSheet.tsx` (shared sheet) + test; texts `missionsMap.*` in lt/en/pl/ru
- Storybook `Map/MissionsMap` (`components/MissionsMap.stories.tsx`, `.storybook/missionsMap/LeafletMissionsMap.tsx`, OSM tiles; `leaflet` dev dependency)
- city-alert-data: `mapColor` in `v1/missions.json` (pink 9 burtininkai, violet 6 kuprinės; missing = blue) and in the format schema (`scripts/lib/data-format.js`). Replaces the earlier `series` idea (2026-12-01: universal colour names, so new missions just pick one)

- Mission marker = cover picture (`missions.json` `image`) in a rounded square framed in the mission colour, 48 dp (`generateMissionCoverMarkerSVG`); flag disc (48 dp) when no cover. Storybook draws it from the data image URL. **Native: pre-render** one PNG per cover (generator composes `assets/images/covers/<file>` into the frame, writes a static require table, like the badges); a mission whose cover is not bundled keeps the flag. Not loaded from the network in the marker (Android blank markers, iOS #5956)

- Selection: zooming out closes the open sheet; so does the mission going into a number or off the map (`selectionAfterMove`); panning and zooming in keep it

- Tap on a mission while the map shows groups (e.g. Biržai alone on the country view): flies to its area filling ~60% of the width (`missionTapCamera`) and opens the sheet; in the areas view a tap only opens the sheet
- PNG generation: `npm run markers:missions-map` (only `mission-`, `cluster-` files, task badges untouched) renders flags, numbers and cover markers from git files and writes `utils/missionCoverMarkerImages.ts`, so another computer regenerates them (PNGs are not copied). Decided 2026-12-01: every mission has an explicit `mapColor` (13 blue added, data test `__tests__/mapColor.test.ts`); the script makes one cover marker per geo mission cover + its colour (12 files × 3 densities, ~0.7 MB) from `city-alert-data/v1/missions.json` (`--data <path>`; fallback config/missions.json) and deletes unused ones. A colour changed in the data shows the flag until the script runs again and a new build ships. New missions: `npm run covers:sync` (bundles the cover) then `npm run markers:missions-map`. Remote (server-rendered) markers discussed as option C, not chosen

- Number circles: translucent style in Storybook (green 40% fill, solid 3 dp border with a thin white edge, dark number with white halo) vs solid; PNGs still solid until chosen. Area borders 3 dp (4 selected), rings of 180 corners (Leaflet smoothFactor 0, else it drops corners). Area borders got the same thin white edge (white outline under the border, `areaEdgeWidth`; native: a second non-tappable Polygon under the area)

- Native (2026-12-01): `components/MissionsMap.tsx` (Polygon areas + untappable white edge Polygon, image Markers with `tracksViewChanges={false}` and fixed zIndex by area size, `initialCamera`, `moveOnMarkerPress={false}`, no player dot), `MissionsMap.web.tsx` (null), `components/GeoViewSwitch.tsx`; Geo tab in `app/challenges/index.tsx`: switch, map mounted only while the Geo tab is shown and the screen focused, tab swipe off on the map, not on web, not during a game. Rollback flag `missions_map` (PostHog, default on, utils/featureFlags.ts). Opening view: missions within 40 km of the player (Vilnius → Vilnius + Trakai), else all (`initialMapBbox`, `cameraForBbox`). Numbers: translucent PNGs (`CLUSTER_STYLE`). Tests: `MissionsMap.test.tsx` (mocked react-native-maps), `GeoViewSwitch.test.tsx`

- (2026-12-02) Kept alive, measured: once opened the map stays mounted while the mission list screen is open; the list and other tabs only hide it (`components/GeoScene.tsx`, opacity 0, no touches). Opening a mission replaces the screen, so the map is removed; the next one opens on the last camera and view (list / map), remembered in memory for the launch (`utils/missionsMapSession.ts`, `bboxForCamera`) - back from a mission returns to the map. Never during a game. ⚡ panel: `missions map created / removed #n · alive n · JS heap n MB` (`utils/mapInstances.ts`) and `missions map ready / loaded`; native memory only via `adb shell dumpsys meminfo`. PostHog: `missions_map_view_changed`, `_loaded`, `_group_tapped`, `_mission_selected`, `_mission_opened` (docs/POSTHOG_SETUP.md). Zoom tolerance 0.05 (`zoomLevel`): Android settles at 11.98 for 12, a number tap did nothing before

- (2026-12-04, `ef4792a` on `prod2`) iOS fixes after the first prod build:
  - Tap on a mission area did not open the sheet: on iOS the overlays' `onPress` is a bubbling event, so the area tap also reached the map's `onPress` (`action: 'polygon-press'`), which closed the sheet. `mapPressClosesSheet` (`utils/taskPopupState.ts`, already used by the game map for `marker-press`) now ignores `polygon-press` too, and `MissionsMap` uses it.
  - Groups went missing at random after zooming (e.g. 11 splits, only Kaunas 3 shows, Vilnius appears after a later move). Not the marker image (plain pins went missing too) and not the clustering (the view log listed the group). Cause: React Native 0.81's legacy view interop (`RCTLegacyViewManagerInteropComponentView.mm`), which react-native-maps 1.20.1 runs through on iOS, removes a child by index at once but defers a child inserted in the middle to the end of the update; once markers are added and removed in one update while others stay, the native order drifts from React's and a later removal takes the wrong marker. Fix: all areas and markers sit in one `React.Fragment` whose key changes with the drawn set, so each change removes everything from the end and appends again. Android applies children in order, so it should not have this bug (read from the code, not seen on a device); the fix runs there too.
  - PostHog `missions_map_loaded` was sent after every pan / zoom on iOS (Google calls `onMapLoaded` after each tile render; ~150 events in a few minutes of testing); now once per map instance.
  - Log row `missions map view` (zoom, mode, bbox, what should be drawn) on each settled camera, kept for future reports.
  - Tests (offline, `block-net`): `MissionsMap.test.tsx` 15/15, `taskPopupState.test.ts`; full unit suite 4358 passed, 1 failed (`hrefLinksValidation`, needs the network). tsc 107 (baseline 106; none in the changed files).
  - Also in the commit: Gradle cache `modules/app-memory/android/.gradle/` untracked and ignored.

Device check (Android + iOS; iOS done 2026-12-04, Android pending): pictures and numbers draw (no blank/red markers), taps on numbers / pictures / areas, smooth pan + zoom with areas, opening view from Vilnius and Kaunas, sheet + "Atidaryti misiją", leaving the tab and coming back, tab swipe on the list still works.

## 0. Decisions (2026-12-01)

| # | Decision |
|---|----------|
| D1 | Placement: Geo tab gets a "Sąrašas / Žemėlapis" switch (§3 A); tab swipe off while the map is shown |
| D2 | Up close every mission is its own circle, coloured by mission series: pink = burtininkai, violet = kuprinė, blue = all others. Clusters only further out (§2.2) |
| D2a | Series comes from a new optional `series` field in `missions.json` (`wizard` \| `kuprine`; missing = other), so it can be changed in the data without an app release; colours per series live in the app |
| D3 | Virtual missions are not on the map |
| D4 | Clustering with `supercluster` (dependencies are fine when useful) |
| D5 | Storybook: interactive web map (§4); Leaflet recommended over Google (no key, checkable here), to confirm |

Idea: a map of the missions. It opens around the player (e.g. Vilnius). Missions close to
each other show as one coloured circle with a number; zooming in or tapping the number
zooms in until single missions show. A single mission can show its name and cover.

## 1. What we have

| Item | Fact | Source |
|------|------|--------|
| Map library | `react-native-maps` 1.20.1 (pinned by Expo SDK 54), `PROVIDER_GOOGLE` on Android and iOS | `package.json:75`, `components/NativeMapView.tsx:504` |
| Staying on 1.20.1 | Decided: newer versions add iOS marker regressions | spec 005 `backlog.md` (item on #5956 / #5953) |
| Markers | Static PNG badges via `image` + `tracksViewChanges={false}`; iOS bug: a `zIndex` change can make a marker invisible | spec 005 `backlog.md` 4c, #5956 |
| Clustering | None in `react-native-maps`; spec 005 rejected it for *task* markers (player must see every task) | `research-task-markers.md` O11 |
| Map instances | Game map: one `GlobalMapView` in `app/_layout.tsx`, from `/team-name-intro` to game end, hidden (opacity 0) elsewhere. Route preview: new instance per open in a `Modal` | spec 005 `backlog.md` item 30 |
| Web | `react-native-maps` is native-only; web uses Leaflet (`NativeMapView.web.tsx` → `WebMapView`) | `components/NativeMapView.web.tsx` |
| Mission coordinates | Every mission in `missions.json` has `location`, most also `startLocation`; the Geo tab already sorts by distance from `lastKnownGoodLocation` | `app/challenges/index.tsx:58`, `:209` |
| Mission count | 28 in `missions.json`, 21 geo; per language roughly 10–15 shown | `city-alert-data/v1/missions.json` |
| Mission list tabs | `react-native-tab-view` with swipe, `lazy` (a tab mounts on first visit and **stays mounted**) | `app/challenges/index.tsx:534-541` |

## 2. How it would work

### 2.1 Clustering

- Points: geo missions of the app language (the list's filter, `checkLocation !== false`),
  at `startLocation ?? location`.
- On every `onRegionChangeComplete`: zoom from `longitudeDelta`, recompute clusters only when
  the integer zoom changes (or the visible area leaves the computed area). At ~15 points the
  calculation itself is negligible; what costs is changing native markers, so the marker set
  must change only when the clusters really change (stable `key` per cluster / mission).
- Tap on a cluster: `animateCamera` to the zoom where it splits (or `fitToCoordinates` of its
  missions).
- When the circles separate (LT geo missions, start points, 44 dp circle; computed from
  `missions.json`):

  | Pair | Distance | Separate from zoom |
  |------|----------|--------------------|
  | ona – bernardinu_burtininkas | 195 m | 14.3 |
  | vilnius_kuprine – bernardinu_burtininkas | 258 m | 13.9 |
  | ona – vilnius_kuprine | 438 m | 13.2 |
  | trakai_kuprine – traku_burtininkas | 332 m | 13.6 |
  | klaipedos_burtininkas – klaipeda_kuprine | 342 m | 13.5 |
  | kaunas_kuprine – kauno_burtininkas | **3 m** | never (20.1) |

  So in Vilnius old town single circles show from about zoom 14 (street level); a city view
  (~12) shows one or two clusters.
- Missions on the same spot never split (Kaunas kuprinė and burtininkas, ~3 m). Since the wish
  is to see both colours, from the last cluster zoom (e.g. 15) such a group is drawn as circles
  side by side (small fixed offset in dp, "fan out"), not as a list.
- **`supercluster`** 9.1.0 (Mapbox, ISC, depends only on `kdbush`): `getClusters(bbox, zoom)`,
  `getClusterExpansionZoom(id)` for the tap, `getLeaves(id)` for the fan-out. Runs the same on
  native and web, so the Storybook map shows the same clusters.
- Native Google clustering (android-maps-utils `ClusterManager`, iOS utils) is not exposed by
  `react-native-maps`; would need a native module. Not worth it for this size.

### 2.2 Markers

- **Cluster circle with a number**: pre-rendered PNGs (2 … 20 and "20+"), made by the existing
  generator (`scripts/generate-marker-images.ts`), same as task badges. No snapshot step, no
  blank marker, no `tracksViewChanges`. One neutral colour (e.g. brand green), since a cluster
  mixes series.
- **Single mission**: a badge PNG in its series colour (D2). `missions.json` has no series
  field today (fields checked: `code`, `city`, `locked`, …; no `series` / `type`); the series
  can be guessed from the code (`*_burtininkas`, `*_wizard_en`, `*_kuprine`, `*_fairy_en`) but a
  new optional field `series` (`wizard` | `kuprine`, others default) in city-alert-data is
  cleaner. Paid is a separate fact (`locked`; e.g. `birzu_burtininkas` and
  `zveryno_burtininkas` are free) – colour by series, not by paid. **Name and cover not inside
  the marker**: a marker with text and a picture is a custom view rasterised to a bitmap
  (Android), the cover would have to be loaded before the snapshot (blank marker trap), and iOS
  has the `zIndex` / iconView bugs. Instead a tap opens a bottom sheet like the task sheet: cover
  (`useMissionCover`), title, duration, "Atidaryti" → mission start screen. Text-only name labels
  at high zoom are possible later (short `tracksViewChanges` window, no images).
- Do not change `zIndex` of existing markers on selection (iOS #5956).

### 2.3 Camera at open

- Player location already known (`lastKnownGoodLocation` / `lastKnownLocation`): centre there,
  city zoom (~12).
- Not known: fit all shown missions (Lithuania). Do not ask for location permission just by
  opening the map; the recenter button can ask.
- Remember the last camera for the session, so going back to the map does not jump.

### 2.4 One map instance

- The missions map lives only while it is on screen: unmount when the user leaves the map view /
  tab or the screen loses focus (`useIsFocused`). Without this, `lazy` keeps it mounted after the
  first visit, and the route preview (`Modal` on `challenge/[id]`) would be a second instance
  while the list screen stays in the stack.
- During a game the game map (`GlobalMapView`) already exists. The mission list is still
  reachable then (language chips are disabled, `canChangeLanguage`). Simplest: no missions map
  during a game (button disabled / short note).
- Reusing the game map's native view for the missions map would be the literal single instance,
  but it is mounted under every screen with its own markers, camera and gestures; too fragile for
  the PoC. Recreating a map costs a moment after the first one in the process (SDK already
  initialised) [UNVERIFIED: measure with the ⚡ Timings panel, spec 005].
- Cost: mobile SDK map loads, see spec 005 item 30 (check Billing → Reports).

### 2.5 Gestures

The tabs swipe sideways (`TabView`). A map inside would fight with that: horizontal pan would
change the tab. `swipeEnabled` must be off while the map is shown.

## 3. Where to put it (to decide)

| Option | For | Against |
|--------|-----|---------|
| **A. Geo tab: "Sąrašas / Žemėlapis" switch** | The map is only meaningful for geo missions; no new tab; list stays default | Tab swipe off while map shown |
| B. Map button in the top row, language chips shrunk to one "LT ▾" | Map reachable from every tab; frees the row | Language less visible; virtual missions have no place on a map |
| C. Fifth tab "Žemėlapis" | Simple to find | Tab bar already full (4); swipe conflict anyway |

Leaning A; B can come with it if the language chips need the room anyway.

## 4. Storybook

- `react-native-maps` 1.20.1 has no web map: `lib/MapView.web.js` only exports
  `react-native-web`'s `UnimplementedView`. Storybook (react-native-web) cannot show the native map.
- **Real Google map in Storybook** (D5): a `MissionsMap.web.tsx` on
  `@vis.gl/react-google-maps` 1.10.2 (MIT; Google's React wrapper of the Maps JavaScript API).
  Same props as the native `MissionsMap`, same `supercluster` clusters, same badge PNGs, same
  `customMapStyle` JSON (the JS API takes `styles` when no map ID is used). So zoom, cluster taps
  and the fan-out can be tried in the browser on real Google tiles. It is a second renderer of the
  same data, not the native component: native-only issues (marker bitmaps, iOS `zIndex`) still
  need the device check.
- Needs a **Maps JavaScript API key** (browser key restricted to `http://localhost:6006/*`) on
  the Google Cloud project, read from env (`STORYBOOK_GOOGLE_MAPS_API_KEY`, never committed).
  Map loads are billed under Dynamic Maps with a monthly free amount – a few Storybook loads a
  day are far inside it [check in Billing].
- Without a key the story falls back to the **static** view: map screenshot (as
  `CleanMapBackground`) with markers placed by the same projection at 3 zoom levels + the
  mission sheet. No network.
- This machine does not call Google Cloud (team rule), so the Google story is built here but
  checked by the user with their key; the static story and unit tests are checked here.
- Clustering itself: unit tests (pure module), no map needed.

## 5. Complexity

| Part | Complexity | Why |
|------|------------|-----|
| Clustering module (`supercluster` + fan-out) + tests | LOW | Library does the grouping; fan-out and zoom mapping are small |
| Cluster / mission badge PNGs | LOW | Existing generator |
| Native missions map component (camera, clusters, taps, sheet) | MEDIUM | Patterns from `NativeMapView`, but new screen logic |
| Placement in the list screen (switch, swipe off, unmount on blur, no map during a game) | MEDIUM | `TabView` behaviour, focus handling |
| Storybook static | LOW–MEDIUM | Projection like the task sheet stories |
| Storybook Google map (`@vis.gl/react-google-maps`) | MEDIUM | Second renderer of the same data; key setup |
| Overall PoC | MEDIUM–HIGH | Several parts, device checks on Android + iOS |

## 6. PoC order

1. Clustering module (`supercluster`, fan-out for one spot) + unit tests.
2. Badge PNGs (cluster numbers, one per series).
3. Storybook: `MissionsMap.web.tsx` on Google (with key) + static fallback (3 zoom levels + sheet).
4. Native `MissionsMap` in the Geo tab behind a switch (feature flag), unmount on blur, swipe off.
5. Device check: Android low-end + iOS – pan/zoom smoothness, marker taps, time to show (⚡ Timings),
   memory with the map open and after closing.

## 7. Open questions

1. Storybook map: Leaflet (recommended) or Google (needs a Maps JavaScript API key)?
2. Exact shades of pink / violet / blue (in the Storybook story).
