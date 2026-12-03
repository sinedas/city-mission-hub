# Task Marker Visibility on the Native Google Map — Analysis

**Scope**: why task markers are hard to see on `react-native-maps` (PROVIDER_GOOGLE) in
`components/NativeMapView.tsx` (in-game) and `components/NativeRouteMapView.tsx` (route
preview), and what to do about it. Analysis only; no code was changed or run.

**Branch / state analysed**: `reactmap`, uncommitted working tree (mapType `standard`,
`components/NativeTaskMarkerIcon.tsx`, `outerOutlineEnabled`, `darkNotAttemptedEnabled`).

**Convention**: `[UNVERIFIED]` = not confirmed by source code or an on-device check.
Tile colours used for contrast maths are approximations (Google does not publish the
SDK basemap hex values), so ratios are indicative, not exact.

---

## 1. Summary and recommendation

The markers are hard to see for a combination of reasons, none of which is fixed by
the recent tweaks alone:

1. **The glyph carries the status colour directly on the map, with no backing shape.**
   Status colours are mid-luminance (contrast 1.9–4.3:1 against Google's light grey
   land), and the most important one — amber `started`, used for the start /
   next task — is the weakest at ~1.9:1. On satellite imagery almost every colour falls
   to 1.0–2.4:1.
2. **The white stroke does nothing on the standard map** (white vs light-grey land
   ≈ 1.1:1). It was designed for OSM/Leaflet, which also had a working CSS drop-shadow.
3. **The shadow almost certainly does not render on Android.** The shadow* props are
   iOS-only in React Native, `elevation` needs an outline (the wrapper View has no
   background), and the marker is rasterised with `View.draw()` into a software
   `Canvas`, where elevation shadows are not drawn [UNVERIFIED on device — see §2.4].
4. **The dark outline that was added is real but thin** (~1.7 dp visible ring, partly
   covered by the white stroke) and is clipped on the right edge of the book glyph by
   the 24-unit viewBox.
5. **Small coloured area**: the shield fills roughly 21×27 dp of a 32 dp box; the
   camera has a large hole; the book is two thin halves. Google's own pins and most
   location games use a solid filled badge/pin with a contrasting border.
6. **Red/green carry status alone**: under deuteranopia simulation, `completed` and
   `failed` become practically identical (contrast 1.01:1 between them).
7. **The muted map style already in the repo (`constants/mapStyle.ts`) is not wired
   in** — `customMapStyle` is not passed to either `MapView`.

**Recommended default (Variant A, "badge")**: a filled 32 dp status-coloured disc with
an 18 dp white glyph, a 2.5 dp white border and a 1 dp dark hairline, plus a "baked"
shadow ring drawn in the SVG (not RN shadow props); the next/start task at 40 dp and
highest zIndex; completed tasks slightly smaller; a revised palette (§5) and the
`MAP_STYLE_MUTED`-derived `customMapStyle` from §6 on `mapType="standard"`. Put each
of these behind `MARKER_CONFIGURATION` switches so they can be compared on device.
Keep custom views for now (the snapshot path is adequate for ~20–30 markers); move to
pre-rendered PNGs only if on-device profiling shows a problem.

---

## 2. Root causes (evidence)

### 2.1 Glyph-as-marker with mid-luminance colours

- Colours: `utils/markerIcons.ts:30-37` (`STATUS_COLORS`), dark not-attempted override
  `utils/markerIcons.ts:40-47`, switch `constants/gameDefaults.ts:250`.
- The fill colour is applied straight to the glyph path
  (`components/NativeTaskMarkerIcon.tsx:101-106`); there is no background disc/pin.
- Leaflet uses the same model (`utils/mapTemplate.ts:82-87` — "no background, just the
  icon") but sat on OSM Carto tiles plus a CSS `drop-shadow` filter
  (`utils/markerIcons.ts:183-187`), which does render in a WebView.
- See the contrast table (§3): amber `started` 1.92:1, `dead_zone` 1.94:1,
  old grey `#9ca3af` 2.27:1 on light land. WCAG 1.4.11 (non-text contrast) asks for
  3:1 for graphical objects needed to understand content
  ([W3C WCAG 2.1 SC 1.4.11](https://www.w3.org/WAI/WCAG21/Understanding/non-text-contrast.html)).
  Only `failed` and dark grey `#6b7280` reach ~4.3:1; blue and green sit at ~3.3:1, and
  every colour drops below 3:1 on parks and water.

### 2.2 White stroke is invisible on light tiles

- `strokeColor: 'white'`, `strokeWidth: 1.5` (`constants/gameDefaults.ts:236-239`).
- White vs approximated Google land `#F2F2F2` ≈ 1.12:1, vs roads 1.00:1. It only helps
  on satellite (3.6–10.6:1), i.e. on the `hybrid` map that was just switched off
  (`components/NativeMapView.tsx:462`, `components/NativeRouteMapView.tsx:101`).
- The white stroke is centred on the path, so 0.75 units (1 dp) of it also eat into
  the coloured fill, further shrinking the coloured area.

### 2.3 Dark outline: present, thin, and clipped on one glyph

- `outerOutlineWidth: 4` in a 24-unit viewBox drawn at 32 dp
  (`constants/gameDefaults.ts:243-245`, `components/NativeTaskMarkerIcon.tsx:90-99`).
  1 unit = 1.33 dp. The dark stroke extends 2 units outside the path; the white stroke
  covers the first 0.75 of those, leaving a **~1.25 unit ≈ 1.7 dp** dark ring.
- Its contrast is good where it is visible (composite `#333945` vs land ≈ 10:1), but
  1.7 dp at 85 % opacity is a hairline at arm's length outdoors.
- **Clipping** (geometry from `utils/markerIcons.ts:69-86`):
  - shield: x 4–20, y 2–22 → outline reaches 0–24: touches the edge, not clipped.
  - camera: x 2–22 → outline reaches 0 and 24: touches, not clipped.
  - **book: right page ends at x = 23 → outline reaches x = 25, so ~1 unit (1.3 dp)
    of the dark ring is cut off on the right**, assuming `react-native-svg` clips to the
    `Svg` bounds (its default on Android) [UNVERIFIED visually]. Fix: `viewBox="-2 -2 28 28"`
    (or equivalent padding) when the outline is on.
- **Camera lens**: the outline is also stroked around the lens hole and inner circle,
  producing white/dark/white rings at sub-pixel widths inside the camera — the glyph
  reads as a smudge rather than a camera at 32 dp. Cosmetic, but it reduces glyph
  recognisability.

### 2.4 Shadow / elevation on Android

- `NativeTaskMarkerIcon.tsx:79-88` sets `shadowColor/shadowOffset/shadowOpacity/
  shadowRadius` and `elevation: 4` on a View **without a background**.
- React Native: `shadowOffset`, `shadowOpacity`, `shadowRadius` are iOS-only; Android
  shadows come from `elevation` (and `shadowColor` on API 28+)
  ([RN shadow props](https://reactnative.dev/docs/shadow-props)). Android derives the
  elevation shadow from the view outline; a transparent View has no outline, so no
  shadow even in normal UI ([background on outline-based shadows](https://codemia.io/knowledge-hub/path/android_elevation_not_showing_a_shadow)).
- react-native-maps rasterises custom marker views itself:
  `node_modules/react-native-maps/android/src/main/java/com/rnmaps/maps/MapMarker.java:524-546`
  (`createDrawable()` → `Bitmap.createBitmap(width, height, ARGB_8888)` → `this.draw(canvas)`
  on a plain `new Canvas(bitmap)`), then `BitmapDescriptorFactory.fromBitmap(...)`
  (`MapMarker.java:451-466`). Elevation shadows are produced by the hardware
  RenderNode pipeline, which is not supported on a software canvas
  ([Android RenderNode docs](https://developer.android.com/reference/android/graphics/RenderNode);
  [forum report: snapshots don't capture elevation](https://b4x.com/android/forum/threads/b4xview-snapshot-does-not-capture-elevation.138642)).
  Conclusion: **on Android the marker shadow is very likely absent** [UNVERIFIED on device].
  Any shadow must be drawn as geometry inside the SVG.
- iOS (Google provider) is different: `AIRGoogleMapMarker.m:64-69` sets a live
  `UIView` as `GMSMarker.iconView`, so CALayer shadows probably do render there
  [UNVERIFIED]. The two platforms therefore currently look different.
- Same applies to the player ring shadow (`NativeMapView.tsx:579-583`). The ring
  itself is `rgba(255,255,255,0.9)` (`NativeMapView.tsx:66`) — also ~1.1:1 on the
  standard map, i.e. the player-ring readability fix was tuned for hybrid.

### 2.5 Size and density

- `iconSize: 32`, `touchTargetSize: 44` (`constants/gameDefaults.ts:229-232`).
- Shield coloured area ≈ 16×20 units × ~0.8 fill ≈ 255 units² ≈ **~450 dp²**. A 32 dp
  disc is ~800 dp²; a 36 dp disc incl. border ~1000 dp² (≈2.2×).
- Ground scale at the in-game zoom 15–16 (`NativeMapView.tsx:31-33`): 156543 ×
  cos(lat) / 2^z m/dp → at lat 54.7° (Vilnius/Klaipėda) ≈ 2.8 m/dp at z15, 1.4 m/dp at
  z16. A 36 dp marker covers ~100 m at z15 / ~50 m at z16. Tasks closer than that will
  overlap — same as on Leaflet, which used the same size. Teardrop pins overlap more in
  the vertical direction.
- Google's default red pin is roughly 27×43 px at 1× [UNVERIFIED — not documented
  in pixels; JS `PinElement` only exposes a `scale` multiplier,
  [docs](https://developers.google.com/maps/documentation/javascript/advanced-markers/basic-customization)].
  So 32 dp of mostly-outline glyph is visibly "lighter" than Google's own markers.

### 2.6 Base map competes (no custom style applied)

- Neither `MapView` passes `customMapStyle` (`NativeMapView.tsx:443-463`,
  `NativeRouteMapView.tsx:82-102`). `constants/mapStyle.ts:13-80` (`MAP_STYLE_MUTED`)
  exists, is listed in the migration plan as "Muted Google style", but has **no
  importer** (grep for `MAP_STYLE_MUTED` finds only its definition).
- Google's 2023+ palette uses grey roads, teal water and mint parks
  ([9to5Google](https://9to5google.com/2023/11/29/google-maps-colors-update/),
  [Android Central](https://androidcentral.com/apps-software/android-auto/google-maps-new-colors-for-android-auto)) —
  these sit in the same luminance band as green/blue/grey markers. Whether the Maps SDK
  tiles use exactly the consumer-app palette is [UNVERIFIED].
- `showsPointsOfInterest={false}` removes POI icons but street labels, transit and
  building outlines remain.
- Note `NativeMapView.tsx:459-461` still says "Satellite imagery + road labels ...
  `standard` was tried and rejected: Google only draws building geometry from ~zoom
  16" while line 462 is `mapType="standard"`. Either the comment is stale or the
  building concern was knowingly accepted — needs a decision (see §8).

### 2.7 Colour-only status, red/green conflict

Machado (2009) full-severity simulation of the current colours:

| Pair | Deuteranopia contrast | Protanopia contrast |
|---|---|---|
| completed `#059669` vs failed `#dc2626` | **1.01** (both olive ≈ `#847f6c` / `#8f801b`) | 2.03 |
| completed vs not_attempted `#6b7280` | 1.21 | 1.37 |
| failed vs not_attempted | 1.22 | 1.49 |

Shape encodes task *type* (shield/camera/book), not status, so colour-deficient players
(~8 % of men) cannot tell done from failed from untouched. Redundant encoding (badge,
size or opacity) is needed if this matters.

### 2.8 Smaller contributing factors

- **Equal zIndex for all tasks** (`NativeMapView.tsx:68-70`, `:388`): overlap order
  between tasks is arbitrary, so the amber next/start marker can end up under a grey
  or completed one. Route preview sets no task zIndex at all (`NativeRouteMapView.tsx:112-121`).
- **Anchor mismatch**: in-game markers set no `anchor`, so Android uses `(0.5, 1.0)`
  (`MapMarker.java:498-502`) — the 44 dp box's bottom edge sits on the coordinate and
  the glyph centre is drawn ~22 dp *above* the task location. Leaflet used a centre
  anchor (`utils/markerIcons.ts:196-201`), and the route preview uses
  `anchor={{x:0.5,y:0.5}}` (`NativeRouteMapView.tsx:115`). Not a visibility cause, but
  it matters for any redesign (a pin needs `(0.5,1)`, a badge needs `(0.5,0.5)`).
- **"Next task" highlight only exists in virtual missions** (`utils/taskPopupState.ts:45-51`)
  and in the route preview (first task, `utils/taskHelpers.ts:128-141`). Geo missions
  have no next-task emphasis.

---

## 3. Contrast table (WCAG relative-luminance ratios)

Background hex values are **approximations** of typical tiles (standard: land, buildings,
roads, parks, water; satellite: roofs, asphalt, trees) plus two `MAP_STYLE_MUTED`
colours. ≥3.0 meets SC 1.4.11 for the shape edge.

| Status colour | land ~#F2F2F2 | bldg ~#E8E9ED | road #FFFFFF | grey road ~#DADCE0 | park ~#C3ECB2 | water ~#AADAFF | teal water ~#90DAEE | sat roof ~#8A8782 | sat asphalt ~#4A4A4A | sat trees ~#34432C | muted land #F4F2EE | muted park #D9E7D2 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| not_attempted old #9ca3af | 2.27 | 2.09 | 2.54 | 1.85 | 1.93 | 1.71 | 1.63 | 1.41 | 3.49 | 4.17 | 2.27 | 1.97 |
| not_attempted dark #6b7280 | 4.32 | 3.98 | 4.83 | 3.52 | 3.67 | 3.26 | 3.10 | 1.35 | 1.83 | 2.19 | 4.32 | 3.76 |
| started #f59e0b | **1.92** | 1.77 | 2.15 | 1.56 | 1.63 | 1.45 | 1.38 | 1.67 | 4.13 | 4.93 | 1.92 | 1.67 |
| processing #3b82f6 | 3.29 | 3.03 | 3.68 | 2.68 | 2.80 | 2.48 | 2.36 | 1.03 | 2.41 | 2.88 | 3.29 | 2.86 |
| completed #059669 | 3.37 | 3.11 | 3.77 | 2.74 | 2.86 | 2.54 | 2.41 | 1.05 | 2.35 | 2.81 | 3.37 | 2.93 |
| failed #dc2626 | 4.31 | 3.98 | 4.83 | 3.52 | 3.67 | 3.26 | 3.09 | 1.35 | 1.84 | 2.19 | 4.32 | 3.75 |
| dead_zone #c9a8a8 | **1.94** | 1.79 | 2.18 | 1.58 | 1.65 | 1.47 | 1.39 | 1.64 | 4.07 | 4.86 | 1.95 | 1.69 |
| white stroke #FFFFFF | 1.12 | 1.21 | 1.00 | 1.37 | 1.32 | 1.48 | 1.56 | 3.58 | 8.86 | 10.58 | 1.12 | 1.29 |
| dark outline (composite) | 10.35 | 9.82 | 11.24 | 8.94 | 9.18 | 8.39 | 8.05 | 4.08 | 1.84 | 1.59 | 10.37 | 9.35 |

Glyph-on-badge contrast (relevant for the badge/pin variants):

| Fill | white glyph | dark glyph #111827 |
|---|---|---|
| #f59e0b amber | 2.15 | **8.26** |
| #3b82f6 / #2563eb blue | 3.68 / **5.17** | 4.82 / — |
| #059669 / #047857 green | 3.77 / **5.48** | 4.71 / — |
| #dc2626 red | **4.83** | 3.67 |
| #475569 slate | **7.58** | — |

Reading: on the standard map, the *outline* is what makes a marker findable, the *fill*
is what makes it identifiable. Today the outline is 1.7 dp and the fill area is small,
so both are weak. On satellite the opposite holds (white works, dark outline doesn't).
A white border + dark hairline around a solid fill works on both.

Method: sRGB → linear, L = 0.2126R + 0.7152G + 0.0722B, ratio (L1+0.05)/(L2+0.05); the
outline is composited at alpha 0.85 over each background; colour-blind simulation uses
Machado et al. 2009 severity-1 matrices. Script kept out of the repo (scratchpad).

---

## 4. Options catalogue

| # | Option | Pros | Cons | Complexity |
|---|---|---|---|---|
| O1 | **Badge**: solid status-coloured disc, white glyph inside, white border + dark hairline | Largest coloured area per dp; works on light and satellite tiles; glyph contrast controllable per status; centre anchor matches Leaflet/route preview | Departs from current glyph look; legend, tutorial PNGs and Leaflet must follow | MEDIUM (one SVG component + legend + Leaflet SVG string) |
| O2 | **Teardrop pin** with glyph in head | Instantly reads as "a place"; precise tip; Google/Geocaching convention | Taller (40 dp) → more vertical overlap with 20+ tasks; needs anchor (0.5,1) and popup/zIndex review; Google's own pins look similar, may be confused with Google POIs if POIs are re-enabled | MEDIUM |
| O3 | **Enhanced glyph** (current shape, bigger, thicker white halo + dark outline, padded viewBox) | Minimal visual change; consistent with Leaflet web | Fill area still small; camera/book thin parts remain weak; outline-heavy look | LOW |
| O4 | Larger constant size (36–40 dp) | Simple, one config value | More overlap; does not fix colour contrast by itself | LOW |
| O5 | Zoom-dependent size | Smaller when zoomed out, larger when close | Needs `onRegionChangeComplete` → zoom → size bucket → re-arm `tracksViewChanges` for all markers (re-rasterise, possible flicker); Google markers are fixed-size by design | MEDIUM |
| O6 | Palette change (§5) | Fixes amber/dead-zone/grey contrast, better CB separation; one source (`STATUS_COLORS`) feeds all renderers | Changes Leaflet and legend too (intended); brand green slightly darker | LOW |
| O7 | Redundant status encoding (✓/✕ corner badge for completed/failed, or completed rendered smaller/translucent) | Colour-blind safe; de-emphasising done tasks makes open tasks pop | Extra geometry at small size; more combinations if PNGs are used | LOW–MEDIUM |
| O8 | `customMapStyle` (JSON, §6) | Removes clutter and desaturates the base, improving every marker; works on Android + iOS (Google provider); no Cloud console dependency; existing `MAP_STYLE_MUTED` to start from | Ignored for `satellite`/`hybrid`; Google basemap changes can shift look; cannot be combined with `googleMapId` (cloud styling) | LOW |
| O9 | Cloud-based styling (`googleMapId`, supported in RN-maps 1.20.1: `MapManager.java:85-86,136-139`) | Change style without app release; Google's current recommended path | Requires Cloud console map ID per platform, latest renderer; **mutually exclusive with JSON styles** ([Google: cloud & manual styles can't be mixed](https://developers.google.com/maps/documentation/android-sdk/map-ids/customize-maps-overview)); legacy cloud styling being retired ([legacy setup](https://developers.google.cn/maps/documentation/android-sdk/cloud-customization/legacy-setup?hl=en)); `googleMapId` is read from initial props — set once [UNVERIFIED for runtime change] | MEDIUM |
| O10 | **Pre-rendered PNG via `image`/`icon`** | No snapshot step, no blank-marker trap, no `tracksViewChanges`; Android shares one `BitmapDescriptor` per URI across markers (`MapMarker.java:321-339`, `MapMarkerManager.java:113-126`) — cheapest per status change; shadow can be baked in | Asset pipeline: 3 glyphs × 6 statuses × (normal/next) × 3 densities ≈ 108 files; loses runtime single colour source unless generated by a script from `markerIcons.ts`; config switches for on-device comparison become harder | MEDIUM–HIGH |
| O11 | Clustering (e.g. supercluster-based lib) | Solves overlap at low zoom | New dependency (needs approval per CLAUDE.md); in a game the player must see every task — clustering hides targets; missions are ~20–30 tasks, so low value | MEDIUM |
| O12 | Next-task highlight: static (larger + top zIndex + thicker border) | No continuous re-rasterisation | Less eye-catching than motion | LOW |
| O13 | Next-task highlight: pulse | Strong attention cue (Google/Uber use pulses for "you are here") | Android requires `tracksViewChanges=true` on that marker for the whole animation → `ViewChangesTracker` re-snapshots it every 40 ms (`ViewChangesTracker.java:15`); acceptable for **one** marker [UNVERIFIED battery]; alternative: animate a native `Circle` radius (metres, so zoom-dependent) | MEDIUM |
| O14 | z-order by status | Next/open tasks never hidden under done ones | Must stay above the player ring (zIndex 1) for taps (`NativeMapView.tsx:68-70`) | LOW |
| O15 | Back to `hybrid` | Satellite makes white strokes work | Already rejected by user; satellite contrast for coloured fills is the worst in §3; `customMapStyle` doesn't apply | LOW |

### Performance notes (20+ markers, Android)

- Custom views: each marker is a bitmap produced on the UI thread by `View.draw`
  into a 44 dp × density ARGB bitmap (~44×3=132 px square at xxhdpi ≈ 70 KB each).
  While `tracksViewChanges` is true, `ViewChangesTracker` redraws every tracked marker
  every 40 ms (`ViewChangesTracker.java:15-25`), i.e. ≈19 passes per 750 ms window ×
  all markers on each visual change (`NativeMapView.tsx:210-214`). For 25 markers that
  is ~475 rasterisations + `setIcon` per status change — tolerable for occasional
  changes [UNVERIFIED in a release build].
- A badge adds 2–3 SVG primitives per marker; cost difference vs the current
  two-layer glyph is negligible.
- If moving the box from 44 to 48 dp, bitmap memory grows ~19 %; irrelevant at 25 markers.
- PNGs (O10) remove the rasterisation entirely and share bitmaps — the right
  escalation if profiling ever shows jank; the handover plan already names it.

### How comparable products do it

- **Google Maps**: solid filled teardrop pins with a darker border, white glyph in the
  head; selected pin scales up; basemap is deliberately low-saturation
  ([PinElement customization](https://developers.google.com/maps/documentation/javascript/advanced-markers/basic-customization)).
- **Pokémon GO**: renders its own simplified, desaturated basemap from OpenStreetMap
  data ([OSM 20th birthday timeline](https://birthday20.openstreetmap.org/timeline/2017-niantic-switches-to-openstreetmap-as-the-base-map-for-pokemon-go))
  with large, saturated 3D tokens; the point is that the base map is pushed back so
  game objects dominate [UNVERIFIED specific dimensions].
- **Geocaching app**: rounded-square / circular icons in solid type colours with white
  border and status overlays (found = smiley, DNF = frown) — status is encoded by
  glyph, not colour alone [UNVERIFIED — based on app familiarity, no primary source found].
- General marker guidance: contrasting border, keep the glyph inside the silhouette,
  vary shape for colour-deficient users
  ([Mapme](https://cdn.mapme.com/blog/how-to-create-great-map-markers/),
  [Wikimedia Phabricator T131618](https://phabricator.wikimedia.org/T131618)).

---

## 5. Proposed palette (keeps semantics)

| Status | Current | Proposed | Glyph colour on badge | Note |
|---|---|---|---|---|
| not_attempted | #6b7280 (dark) / #9ca3af | **#475569** (slate-600) | white (7.6:1) | 6.8:1 on land; reads as "neutral, open" |
| started / next | #f59e0b | **#F59E0B** (unchanged) | **#111827** (8.3:1) | amber fill is weak on land (1.9:1) → rely on the dark hairline + white border + size; keeps "yellow = next" familiar from Leaflet |
| processing | #3b82f6 | **#2563EB** | white (5.2:1) | 4.6:1 on land |
| completed | #059669 | **#047857** | white (5.5:1) | same hue family as brand green (`mapTemplate.ts:80` already uses #047857 for button hover) |
| failed | #dc2626 | #DC2626 (unchanged) | white (4.8:1) | add ✕ badge for CB safety (O7) |
| dead_zone | #c9a8a8 | **#9F8585** | white (3.4:1) | 3.0:1 on land; still visibly "disabled" |

Red/green remain confusable for deuteranopes whatever the hex; only O7 (✓/✕ corner
badge, or completed rendered smaller/translucent) solves that. The proposed palette
should apply everywhere through `STATUS_COLORS` so Leaflet, legend and native agree.

---

## 6. Design variants (each behind a `MARKER_CONFIGURATION` switch)

Suggested switch: `MARKER_CONFIGURATION.nativeStyle: 'glyph' | 'badge' | 'pin'` plus
`paletteV2Enabled`, `mapStyleEnabled`, `statusBadgeEnabled`, `nextTaskEmphasisEnabled`.
All sizes are dp; all shapes drawn in one `react-native-svg` element; **no RN shadow
props** (they don't reach the Android bitmap) — shadows are drawn as geometry.

### Variant A — "Badge" (recommended default)

- Touch box 48×48, anchor `(0.5, 0.5)` (matches Leaflet and route preview).
- Layers, bottom → top, in an SVG `viewBox="0 0 48 48"`:
  1. Baked shadow: circle r = 18, cx 24, cy 25.5, fill `rgba(0,0,0,0.22)`
     (optionally a second r = 19, `rgba(0,0,0,0.10)` for softness).
  2. Dark hairline: circle r = 18, fill `rgba(17,24,39,0.70)`.
  3. White border: circle r = 17, fill `#FFFFFF`.
  4. Status disc: circle r = 14.5 (29 dp diameter), status fill (§5).
  5. Glyph: existing `ICON_SHAPES` path scaled to 18 dp (transform
     `translate(15 15) scale(0.75)`), fill white, or `#111827` for amber; no stroke.
- Total visible diameter 36 dp; coloured area ≈ 660 dp² (≈1.5× today) **plus** a
  white ring and a dark edge that are visible on any tile.
- Next / start task: disc r = 17.5, white r = 20, hairline r = 21 (42 dp), touch box 48;
  zIndex top.
- Completed (optional, O7): r scaled 0.85 and small 12 dp white ✓ disc at 45°
  bottom-right; failed: same with ✕ on `#DC2626`.
- Legend: `MarkerLegendIcon` renders the same component at `size` 22–24 (scale the
  viewBox) so the legend stays identical.
- Leaflet: emit the same SVG as a string from shared geometry (CSS shadow can stay).

### Variant B — "Pin"

- Box 36×48, anchor `(0.5, 1.0)` (tip on the coordinate).
- Path (viewBox 0 0 36 48): `M18 46 C18 46 4 30 4 18 A14 14 0 1 1 32 18 C32 30 18 46 18 46 Z`
  (head radius 14 dp, height 44 dp).
  1. Baked shadow: small ellipse at the tip, cx 18 cy 46 rx 5 ry 2,
     `rgba(0,0,0,0.25)`.
  2. Pin outline: path stroked 3 dp `#FFFFFF`, plus underlay stroked 4.5 dp
     `rgba(17,24,39,0.70)`.
  3. Fill: status colour (§5).
  4. Glyph 16 dp centred on head (cx 18, cy 18), white / `#111827` on amber.
- Next task: 1.2× (43×58), top zIndex.
- Trade-off: strongest "this is a place" signal, but tallest footprint; check
  overlap with 20+ tasks at z15.

### Variant C — "Enhanced glyph" (closest to today / Leaflet)

- Box 48×48, anchor `(0.5, 0.5)`; glyph drawn at 38 dp in `viewBox="-3 -3 30 30"`
  (fixes the book clipping).
- Layers: dark underlay stroke 5 units `rgba(17,24,39,0.85)` → white stroke 3 units
  (`#FFFFFF`) → fill (status colour, §5), each with `strokeLinejoin="round"`.
  Visible: ~1.0 units white (≈1.3 dp) + 1.0 unit dark (≈1.3 dp); fill area ≈ 1.4× today.
- Camera: draw the lens with fill only (no stroke on the inner circle/hole) to avoid
  the sub-pixel ring smudge.
- Next task 46 dp; top zIndex.
- Pick this if the glyph identity must stay; expect it to remain weaker than A/B.

### Common to all variants

- z-order: next/started 6, failed 5, not_attempted 5, processing 5, completed 3,
  dead_zone 2; player ring stays 1 (`NativeMapView.tsx:68-70`).
- Keep `tracksViewChanges` 750 ms window; bump to ~1000 ms only if the bigger SVG is
  seen blank on first paint [UNVERIFIED need].
- Update tutorial screenshots (`components/tutorial/`) after the choice.

---

## 7. `customMapStyle` proposal

Applies to `mapType="standard"` on Android and iOS-Google. Ignored on satellite/hybrid.
Not combinable with `googleMapId`. Derived from `constants/mapStyle.ts`; it keeps
`landscape.man_made` (building footprints) visible as that file warns.

```json
[
  { "featureType": "poi", "stylers": [{ "visibility": "off" }] },
  { "featureType": "poi.park", "stylers": [{ "visibility": "on" }] },
  { "featureType": "poi.park", "elementType": "geometry", "stylers": [{ "color": "#e3ebdd" }] },
  { "featureType": "poi.park", "elementType": "labels", "stylers": [{ "visibility": "off" }] },
  { "featureType": "transit", "stylers": [{ "visibility": "off" }] },
  { "featureType": "landscape.natural", "elementType": "geometry", "stylers": [{ "color": "#f5f4f1" }] },
  { "featureType": "landscape.man_made", "elementType": "geometry.fill", "stylers": [{ "color": "#ecebe7" }, { "visibility": "on" }] },
  { "featureType": "landscape.man_made", "elementType": "geometry.stroke", "stylers": [{ "color": "#d6d3cc" }, { "visibility": "on" }] },
  { "featureType": "road", "elementType": "geometry.fill", "stylers": [{ "color": "#ffffff" }] },
  { "featureType": "road", "elementType": "geometry.stroke", "stylers": [{ "color": "#e2e0db" }] },
  { "featureType": "road.highway", "elementType": "geometry.fill", "stylers": [{ "color": "#f3efe6" }] },
  { "featureType": "road", "elementType": "labels.icon", "stylers": [{ "visibility": "off" }] },
  { "featureType": "road", "elementType": "labels.text.fill", "stylers": [{ "color": "#8a8f98" }] },
  { "featureType": "road", "elementType": "labels.text.stroke", "stylers": [{ "color": "#ffffff" }, { "weight": 3 }] },
  { "featureType": "administrative", "elementType": "labels.text.fill", "stylers": [{ "color": "#9aa0a6" }] },
  { "featureType": "water", "elementType": "geometry", "stylers": [{ "color": "#cfe3ea" }] },
  { "featureType": "water", "elementType": "labels", "stylers": [{ "visibility": "off" }] }
]
```

Intent: low-saturation, high-lightness base (land/buildings ~#ECEBE7–#F5F4F1, parks and
water desaturated), labels lightened so dark-hairline markers are the darkest objects
on screen. With this style, proposed colours vs land: slate 6.8, blue 4.6, green 4.9,
red 4.3, dead_zone 3.0, amber 1.9 (amber relies on border/size). Note: hiding all
`poi` also hides landmark names some players may navigate by — `poi.attraction` could
be re-enabled as labels-only if desired.

Wiring would be `customMapStyle={MARKER_CONFIGURATION.mapStyleEnabled ? MAP_STYLE_... : undefined}`
on both `MapView`s (iOS requires the Google provider, which both already use).

---

## 8. Risks and open questions (need on-device check)

1. **Confirm the shadow is absent on Android** (compare a marker with
   `shadowEnabled` true/false — expected: identical). If confirmed, remove the RN
   shadow props from markers and the player ring to avoid false expectations.
2. **Book glyph right-edge clipping** — visible at 3× zoom on a screenshot? Fix by
   padding the viewBox regardless of variant.
3. **iOS vs Android parity**: iOS uses a live `iconView` (shadows render, no bitmap
   snapshot); compare the chosen variant on both.
4. **Standard vs hybrid decision**: comment `NativeMapView.tsx:459-461` says standard
   was rejected because buildings vanish below z16; current code uses standard at
   z15/16. Is that accepted? It decides whether `customMapStyle` (standard only) is
   viable at all.
5. **Overlap at z15** for the densest mission (pick the mission with the smallest
   inter-task spacing) with 36 dp badges vs 44 dp pins.
6. **Anchor**: switching in-game markers to a centre anchor (badge) moves them ~22 dp
   down versus today — intended, but players used to the current build may notice.
7. **Outdoor sunlight readability** — contrast ratios assume screen viewing; test
   outside at default brightness.
8. **Release-build performance** of the 750 ms re-track window with the chosen variant
   and 25+ markers (handover says dev-build numbers are not representative).
9. **Colour-blind check**: view the map with Android's "Simulate colour space →
   Deuteranomaly" developer option to judge whether O7 (✓/✕ badges) is needed.
10. Whether Maps SDK tiles match the consumer Google Maps 2023 palette; the contrast
    table uses approximations.
