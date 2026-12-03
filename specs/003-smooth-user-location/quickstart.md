# Quickstart: Smooth User Location on the Mission Map

**Feature**: `003-smooth-user-location` | **Date**: 2026-10-19

All paths are relative to `city-alert/`.

## 1. Where things live

| Concern | File |
|---------|------|
| Tuning constants | `constants/gameDefaults.ts` → `USER_LOCATION_DISPLAY` |
| Latest-wins throttle | `utils/throttleLatest.ts` |
| Position smoothing (pure) | `utils/userLocationSmoothing.ts` |
| Heading choice / gate (pure) | `utils/userHeading.ts` |
| RN orchestration (framework-free) | `utils/mapUserLocationController.ts` |
| React wiring (props, AppState, WebView ref) | `hooks/useMapUserLocation.ts` |
| Compass subscription | `services/location.ts` → `watchDeviceHeading` |
| WebView layer (glide, circle, cone) | `utils/userLocationLayer.ts` |
| Map HTML assembly | `utils/mapTemplate.ts` → `buildMapHtml` |

## 2. Tests

```bash
npm run test:unit -- userLocationSmoothing userHeading throttleLatest userLocationLayer
npm run test:integration -- mapUserLocation
RUN_MAP_E2E_TESTS=true npx vitest run __tests__/e2e/mapUserLocation.test.ts   # opt-in, needs network (unpkg Leaflet) + Playwright Chromium
npm run lint
```

Recorded fix sequences used by the tests are in `__tests__/fixtures/userLocation/*.json` (standing scatter, straight walk, junction turn, building gap, large jump).

## 3. Tuning in the field

Change the values only in `USER_LOCATION_DISPLAY`, then rebuild the dev client.

| Symptom | Adjust |
|---------|--------|
| Dot wanders while standing | lower `qStationary` |
| Dot lags while walking | raise `qMoving`, check that `speed` is reported |
| Dot snaps too often | raise `snapDistanceM` |
| Cone flickers | raise `headingMinDeltaDeg` or lower `headingSmoothingAlpha` |
| Cone switches source at slow pace | widen the gap between `walkingSpeedEnterMps` / `walkingSpeedExitMps` |
| Dot feels stuck | read the DEBUG logs, see §4 step 6 |

## 4. Field test protocol (DoD, NFR-004)

**Setup**:
- Two Android phones of the same model, if possible: A on the build with this feature, B on the current production build. Both fully charged, same brightness, screen-on timeout identical.
- One iPhone for the sanity check.
- Route: an old-town walk of about 1 hour with narrow streets, several junctions, one building entry or underpass, and one 2–3 minute stop.

**Steps**:
1. Start the same geo mission on A and B. Walk the route with both phones held face-up.
2. **Jumps**: on narrow streets, watch the dot on A versus B. The dot on A must not visibly teleport (TC-1 to TC-3).
3. **Lag**: walking straight, the dot on A must not trail your real position by more than about 3 s (TC-4).
4. **Junctions**: stop and turn the phone. The cone on A follows smoothly. Walk off, and the cone follows the walking direction (TC-8, TC-9). Near cars or metal, the cone widens rather than pointing wrong with confidence (TC-10).
5. **Hidden map**: open a task for at least 1 min, then return. The dot appears at once at your position with no glide from the old spot (TC-13, TC-15).
6. **Stuck dot (diagnostics)**: run with `npx expo start` and keep the Metro terminal log. Whenever the dot seems stuck, note the time. In the log, compare:
   - `[LocationService]` "GPS Update received": raw fixes with accuracy.
   - `[GameStore]` "GPS fix not used as good location": fixes worse than 20 m, which the map does not get.
   - `[MapUserLocation]` "Map position": what the map got (`mode`, `accuracyM`, `speedMps`, `gain`, `cone`).

   Raw fixes arriving while no "Map position" appears means accuracy (the good-location rule). "Map position" with `mode: none` or a `gain` near 0 means the smoothing is too strong. No raw fixes at all means GPS or the 1 m `distanceInterval`.
6a. **Landscape**: turn the phone to landscape on the map, stand still, and point the top of the screen at a known street. The cone must point along it. If it is off by about 180°, the rotation sign in `screenRotationDeg` is inverted.
7. **Zoom**: zoom in and out with the buttons while walking. The dot stays on the street with no drift.
8. **Stutter**: watch for animation stutter during glides on the mid-range phone (NFR-002).
9. **Battery**: note the battery % on A and B at the start and end (NFR-004). "Comparable" means a difference within the normal run-to-run variance of the same build. If in doubt, swap the builds between phones and repeat.
10. **iOS**: a short walk with the same checks 2–7 on the iPhone.

**Record**: date, city/route, device models, battery numbers, any tuning changes, and screen recordings of steps 2 and 4. Attach them to the feature's work log.
