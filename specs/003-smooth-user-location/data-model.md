# Data Model: Smooth User Location on the Mission Map

**Feature**: `003-smooth-user-location` | **Date**: 2026-10-19

> **Revision 2026-10-20**: the stale state is withdrawn (spec R3-Q1). `ageMs`, `staleTimer`, `stale` and `STALE` below are historical. `timestamp` remains, used for the smoothing gap rule. The controller also holds `screenRotationDeg` (FR-017).

There is no backend or database change. All entities are in-memory, client-side only, in `city-alert` (React Native) and the map WebView.

---

## 1. StoreLocation (extended, `useGameStore`)

This is the existing object in `lastKnownLocation` / `lastKnownGoodLocation`. The **additive** fields are marked ➕.

| Field | Type | Source | Notes |
|-------|------|--------|-------|
| `latitude` | number | `coords.latitude` | unchanged, used by gameplay |
| `longitude` | number | `coords.longitude` | unchanged, used by gameplay |
| `accuracy` | number (m) | `coords.accuracy` | unchanged; `0` when unknown (today's rule) |
| ➕ `heading` | number \| null (deg, 0 = N, clockwise) | `coords.heading` | `null` if missing or `< 0`. Display only |
| ➕ `speed` | number \| null (m/s) | `coords.speed` | `null` if missing or `< 0`. Display only |
| ➕ `timestamp` | number (epoch ms) | `Date.now()` when the store accepts the fix | Display only (stale rule). Missing on old persisted data, which means "age unknown" and is treated as stale |

**Validation**: gameplay code MUST NOT read the ➕ fields (FR-006). This is asserted by test TC-16.

**Writers**: `updateLocationFromGPS` (watch + 📍 / foreground refresh via `refreshLocationNow`) and `requestLocation` (fast check). `requestAdditionalLocation` ("I'm here") writes only `additionalLocation` and stays unchanged. `updateLastKnownLocation` (selected in `app/task/[id].tsx:80` but never called) writes lat/lng only, so the display treats such an object as having an unknown age.

---

## 2. SmoothingState (`utils/userLocationSmoothing.ts`)

| Field | Type | Meaning |
|-------|------|---------|
| `lat`, `lng` | number | filtered (display) position |
| `variance` | number (m²) | isotropic position variance `P` |
| `lastTime` | number (epoch ms) | `timestamp` of the last fix consumed |
| `initialized` | boolean | `false` until the first fix or after `reset()` |

**Operations** (pure, deterministic):
- `reset()`
- `step(fix, config) → { state, output }`, where `output = { lat, lng, mode: 'snap' | 'glide' | 'none' }`

**Rules** (constants in `USER_LOCATION_DISPLAY`, see research R3):

| Condition | Result |
|-----------|--------|
| not initialized | `snap` to fix, `variance = max(acc, A_MIN)²` |
| `fix.timestamp − lastTime > SNAP_GAP_MS` (10 000) | `snap` |
| distance(predicted, fix) `> SNAP_DISTANCE_M` (50) | `snap` |
| moved `< MIN_MOVE_M` (1.0) after update | `none` (no message; WebView stays idle) |
| otherwise | `glide` to the filtered position |

Boundaries: `>` for snap distance and gap (exactly 50 m or exactly 10 000 ms → glide), and `<` for `MIN_MOVE_M`.

---

## 3. HeadingState (`utils/userHeading.ts`)

| Field | Type | Meaning |
|-------|------|---------|
| `source` | `'course' \| 'compass' \| 'none'` | current direction source |
| `compassSin`, `compassCos` | number | circular EMA of the compass heading |
| `compassAccuracy` | 0–3 | latest calibration level |
| `lastSentDeg` | number \| null | last **unwrapped** angle sent to the WebView |
| `lastSentWidth` | number \| null | last cone width sent |
| `lastSentAt` | number (epoch ms) | time of the last heading message |

**Source selection (hysteresis)**:

| From | To | Condition |
|------|----|-----------|
| compass / none | course | `speed > 1.0` and `heading ≥ 0` |
| course | compass | `speed < 0.7`, or the course becomes invalid, and a compass sample exists |
| any | none | no valid course and no compass sample (TC-11) |

**Cone width**: `course → 35°`; compass accuracy `3 → 35°`, `2 → 60°`, `1 → 120°`, `0 → 180°`.

**Gate (FR-011)**: emit when `|Δ| > 5°` (or the width changed) **and** `now − lastSentAt ≥ 250 ms`. Otherwise keep it as pending and emit it on a trailing timer at `lastSentAt + 250 ms`.

**Unwrap**: `sent = last + ((target − last + 540) % 360 − 180)`.

---

## 4. Messages (RN → WebView)

The full contract is in [contracts/webview-user-location.md](./contracts/webview-user-location.md).

**UserLocationMessage**

| Field | Type | Notes |
|-------|------|-------|
| `lat`, `lng` | number | display (smoothed) position |
| `rawLat`, `rawLng` | number | reported position, used only for popup distance (FR-006) |
| `accuracy` | number (m) | accuracy circle radius (FR-008) |
| `mode` | `'snap' \| 'glide'` | `'none'` outputs are never sent |
| `ageMs` | number | `now − timestamp` (or `Infinity` → `null` in JSON when unknown), used by the stale timer |

**UserHeadingMessage**: `{ deg: number, widthDeg: number }`, or `null` (hide the cone).

---

## 5. MapUserLocationController (`utils/mapUserLocationController.ts`)

| Field | Type | Meaning |
|-------|------|---------|
| `enabled` | boolean | `checkLocation !== false` (FR-016) |
| `live` | boolean | `enabled && isGameActive && onMapScreen && AppState !== 'background'` (iOS 'inactive' and launch-time 'unknown' stay live) |
| `throttle` | throttleLatest | 2000 ms leading + trailing (FR-007, NFR-001) |
| `smoothing` | SmoothingState | |
| `heading` | HeadingState | |
| `headingSub` | subscription \| null | non-null only while `live` (FR-013) |
| `latest` | StoreLocation \| null | latest location seen, even while not live |

**States**

```
            setEnabled(false)
  ┌──────────── DISABLED ◄───────────────┐
  │                                       │
  ▼ setEnabled(true)                      │
 IDLE (not live) ── setLive(true) ──► LIVE
   ▲  - no injections                    │  - on enter: smoothing.reset(); inject snap(latest, ageMs);
   │  - no compass                       │    start compass
   │  - pending throttle cancelled       │  - onLocation → throttle → smoothing.step → inject (glide/snap)
   └────────── setLive(false) ───────────┘  - compass → heading gate → inject heading
                                             - pushNow (📍) → bypass throttle → step → inject
```

---

## 6. WebView UserLocationLayer state (`utils/userLocationLayer.ts`)

| Field | Meaning |
|-------|---------|
| `dot` | `L.marker` in `markerPane`, `zIndexOffset 1000`, non-interactive (created on the first message) |
| `accuracyCircle` | `L.circle` with its own SVG renderer in pane `userLocationBeam` (z 450) |
| `cone` | `L.marker` + `divIcon` in pane `userLocationBeam` |
| `shown` | currently rendered lat/lng |
| `glide` | `{ from, to, startedAt, durationMs, elapsedBeforePause }` or `null` |
| `zoomAnimating` | boolean (frames are skipped while `true`) |
| `raw` | last reported lat/lng (popup distance) |
| `staleTimer` | timeout id |
| `stale` | boolean |
| `heading` | last `{deg, widthDeg}` or `null` |

**Layer states**: `ABSENT` → (first message) → `GLIDING` ⇄ `RESTING`, with `STALE` as an overlay flag.
- `snap` places the layer at the target, clears any glide, and goes to `RESTING`.
- `glide` sets `from = shown`, `to = target` and goes to `GLIDING`.
- When a glide reaches `t ≥ 1`, the layer goes to `RESTING` and the rAF loop stops.
- `STALE` is set when `ageMs + elapsed > staleMs` (30 000) and cleared by any new message. While stale: grey styling and the cone is hidden.
