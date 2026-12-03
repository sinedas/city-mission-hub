# Contract: RN → Map WebView user-location API

**Feature**: `003-smooth-user-location` | **Date**: 2026-10-19

This is not a REST API. The contract is the set of global functions that the map HTML (`utils/mapTemplate.ts` + `utils/userLocationLayer.ts`) exposes on `window`, and that `WebMapView` calls through `injectJavaScript`. Payloads are serialised with `JSON.stringify`, so non-finite numbers become `null`.

All calls are guarded: `if (window.setUserLocation) { ... } true;`. This matches the existing `updateCircle` pattern, which tolerates injections that run before Leaflet has initialised.

---

## `window.setUserLocation(msg)`

Replaces `window.updateUserLocation(lat, lng)` (removed).

```ts
type UserLocationMessage = {
  lat: number;        // display (smoothed) latitude
  lng: number;        // display (smoothed) longitude
  rawLat: number;     // reported latitude  — popup distance only
  rawLng: number;     // reported longitude — popup distance only
  accuracy: number;   // metres, ≥ 0; circle radius
  mode: 'snap' | 'glide';
};
```

> Revision 2026-10-20: `ageMs` and the stale state were removed (spec Clarification R3-Q1).

**Behaviour**

| Condition | Effect |
|-----------|--------|
| `window.checkLocation === false` or preview mode | no-op (FR-016) |
| layers absent | create dot, circle and cone at `lat/lng`. Treated as `snap` regardless of `mode` |
| `mode === 'snap'` | move all layers to the target immediately and cancel any running glide |
| `mode === 'glide'` | animate from the **currently shown** position to the target over `GLIDE_MS` (1000 ms, ease-out cubic), via rAF. A new message mid-glide restarts from the shown position (TC-2) |
| always | `accuracyCircle.setRadius(accuracy)`; store `raw`; refresh any open popup's `#popup-distance-<taskId>` using `raw` |
| during animated zoom | frames are not applied; the glide clock pauses until `zoomend` |
| idle | no rAF callback is scheduled once a glide completes (NFR-003) |
| never | `map.setView` / `panTo` / `flyTo` (FR-015) |

## `window.setUserHeading(msg)`

```ts
type UserHeadingMessage = { deg: number; widthDeg: number } | null;
// deg: unwrapped degrees (may be < 0 or ≥ 360); 0 = north, clockwise
// widthDeg: 35 | 60 | 120 | 180 (cone opening angle)
```

| Condition | Effect |
|-----------|--------|
| `null` | hide the cone (TC-11) |
| layers absent | remember the value; apply it when the dot is created |
| width changed | rebuild the wedge path |
| always | set the inner SVG `transform: rotate(deg)` (CSS transition 250 ms); show the cone |

## `window.centerOnMyLocation(lat, lng)` (unchanged)

The 📍 flow becomes the following:
1. RN `refreshLocationNow`
2. `controller.pushNow(loc)`, which injects `setUserLocation` (glide or snap per the smoothing rules)
3. `centerOnMyLocation(raw)`

## `window.resetUserLocation()`

Removes the dot, circle and cone, and clears the timers. RN calls it when the controller is disabled (mission changes to a non-geo mission while the WebView is reused).

---

## Ordering and frequency guarantees (RN side)

- `setUserLocation`: at most one call per `WEBVIEW_DEFAULTS.locationUpdateInterval` (2000 ms), except for the 📍 `pushNow` and the snap on becoming live. Calls are made only while the controller is live (NFR-001, FR-013).
- `setUserHeading`: at most one call per 250 ms, and only when the angle changes by more than 5° or the width changes. Calls are made only while live (FR-011, FR-013).
- On becoming live, the snap `setUserLocation` comes before any heading message.

## DOM / CSS hooks (for tests)

| Selector | Meaning |
|----------|---------|
| `.leaflet-marker-icon.user-location` | dot (existing class, keeps `pointer-events: none`) |
| `.leaflet-pane.leaflet-userLocationBeam-pane` | beam pane (z-index 450) |
| `.user-location-cone` | cone wrapper; `style.display = 'none'` when hidden |
| `.user-location-cone svg` | rotated element (`transform: rotate(...)`) |
