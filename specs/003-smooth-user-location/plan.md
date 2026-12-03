# Implementation Plan: Smooth User Location on the Mission Map

**Branch**: `003-smooth-user-location` | **Date**: 2026-10-19 | **Spec**: [spec.md](./spec.md)
**Input**: Feature specification `specs/003-smooth-user-location/spec.md`

## Summary

The in-game mission map in `city-alert` (Leaflet in a WebView) shows the player as a blue dot that is deleted and redrawn every ~2 s, at raw GPS positions, with early fixes dropped by a leading-edge throttle. This plan changes how the position is **presented**. It does not change how GPS is requested or how gameplay uses it.

Changes on the React Native side:
- A latest-wins throttle, so no fix is dropped.
- A velocity-aided, accuracy-weighted smoothing filter with snap rules.
- Heading selection: GPS course when walking, the compass (`expo-location` `watchHeadingAsync`) when standing.
- Gating, so nothing is sent while the map is hidden, the game is paused or the app is in the background.

Changes inside the WebView:
- A persistent dot that glides via `requestAnimationFrame`.
- An accuracy circle.
- A Google-style direction beam drawn below task markers.
- ~~A grey stale state.~~ Withdrawn on 2026-10-20 (spec R3-Q1).
- Cone corrected for screen rotation, because the map screen allows landscape (FR-017, added 2026-10-20).
- Zoom-safe animation.

Gameplay keeps using the actual GPS positions (FR-006).

Technical approach and every decision: [research.md](./research.md). Entities: [data-model.md](./data-model.md). WebView API: [contracts/webview-user-location.md](./contracts/webview-user-location.md). Field test and tuning: [quickstart.md](./quickstart.md).

## Implementation Conflicts

**Status**: No Conflicts Found

- `specs/001-fixed-task-ring/plan.md` covers `city-alert-web` mission presentation only. It does not touch the mobile map.
- `specs/main/plan.md` covers Storybook stories. Its planned `MapComponent.stories.tsx` was never created (no map stories exist in `city-alert`), so it has no dependency on `WebMapView` internals.
- `specs/002-persist-current-mission-only/spec.md` has no plan yet. It reduces persisted store size. This feature adds three small fields to the persisted location objects (research R4). That is compatible, and the two features need no ordering.

**Existing behaviour this feature intentionally changes (inside its own scope)**:
- `window.updateUserLocation(lat, lng)` is replaced by `window.setUserLocation(msg)` (`utils/mapTemplate.ts:723`). Its callers are `WebMapView.tsx:247` and `:548`. A grep confirms there are no other callers in the repo.
- The initial dot placed at the map's initial centre (`utils/mapTemplate.ts:308-320`) is removed. The dot appears on the first real position.
- The task popup distance reads the reported position from the latest message, not the marker (`utils/mapTemplate.ts:574-581`).

**Conflict Check Date**: 2026-10-19
**Checked Against**: `specs/001-fixed-task-ring/plan.md`, `specs/main/plan.md`, `specs/002-persist-current-mission-only/spec.md`

---

## Technical Context

**Language/Version**: TypeScript ~5.9 (strict), plus plain ES5-style JavaScript generated as strings for the WebView (matching `utils/mapTemplate.ts`)
**Primary Dependencies**: Expo 54 / React Native 0.81.5, `react-native-webview` 13.15, Leaflet 1.9.4 (unpkg, inside the WebView), `expo-location` ~19.0.7 (`watchPositionAsync` existing, `watchHeadingAsync` newly used), Zustand 4.5. **No new dependencies.**
**Storage**: N/A. Additive optional fields on the existing persisted `lastKnownLocation` / `lastKnownGoodLocation` objects only (research R4).
**Testing**: Vitest 1.x (jsdom) for unit and integration tests. Opt-in Playwright E2E (`playwright` already installed) against the real map HTML. Manual field test for native sensors and battery.
**Target Platform**: Android (primary build target), iOS (sanity check)
**Project Type**: mobile (`city-alert` only)
**Performance Goals**:
- ≤ 1 position message per 2 s while the map is visible (NFR-001).
- ≤ 4 heading messages per second (FR-011).
- Glide at the display frame rate with no visible stutter on mid-range Android (NFR-002).
- Zero rAF work when the player is not moving or turning (NFR-003).
**Constraints**:
- Display only (FC-1).
- No new permissions.
- No change to the GPS request parameters or the gameplay location logic.
- The map view never follows automatically (FR-015).
- Hermes: no `Function.toString()` tricks (research R1).
**Scale/Scope**:
- New files: 7 source files, 5 test files and test fixtures.
- Modified files: `utils/mapTemplate.ts`, `components/WebMapView.tsx`, `components/GlobalMapView.tsx`, `services/location.ts`, `store/useGameStore.ts` (additive), `constants/gameDefaults.ts`.

No NEEDS CLARIFICATION items remain (see research.md "Resolved unknowns summary").

## Constitution Check

**Applicable Constitution**: frontend (+ core)
**Source Documents**:
- `../.ai_project_memory/constitution.md`
- `../.ai_project_memory/constitution-frontend.md`
- `../.ai/0_core_memory/coding-standards.md`

### Compliance Checklist

- [x] **Core 1.1 Single Responsibility**: The work is split into a throttle, a smoothing filter, heading logic, a controller, a hook and a WebView layer, each with one job. The WebView layer gets its own generator file, so `mapTemplate.ts` (822 lines) does not grow further.
- [x] **Core 1.1 DRY, but no wrong abstraction**: `throttleLatest` is shared by the position and heading paths. The haversine helper inside the WebView already exists (`window.calculateDistance`) and is reused there. On the RN side, `services/location.ts` `distanceMeters` is reused.
- [x] **Core 1.1 Root discipline**: no root files. The specs live in `city-mission-hub/specs/003-…`.
- [x] **Core 1.2 Naming**: camelCase for utils, services and hooks (`userLocationSmoothing.ts`, `useMapUserLocation.ts`). No new components.
- [x] **Core 1.3 Error handling**: the compass subscription failure is caught and logged through `getLogger('MapUserLocation')`, and then no cone is shown (TC-11). All WebView calls are guarded (`if (window.setUserLocation)`). Errors are never swallowed silently.
- [x] **Core 1.4 Comments for "why"**: comments explain the zoom pause, the Hermes constraint and the store-throttle decision.
- [x] **Core 2 Security**: no credentials, no new network calls, no new permissions.
- [x] **Core 4 / Coding standards, testing**: unit, integration **and** E2E tests are planned (no test type skipped). The test output must be pristine.
- [x] **FE IV.1 Functional components + hooks**: `useMapUserLocation` is a custom hook. Logic lives in pure modules.
- [x] **FE V.1 Zustand**: only additive fields in `useGameStore`. No new store, no new selectors with `any`.
- [x] **FE VI.1 TypeScript strict**: all new modules are typed. The message types are exported and shared between the controller and the tests.
- [x] **FE IX Anti-patterns**:
  - No new module-level mutable state; the controller instance lives in a `useRef`.
  - No hardcoded tuning values; they live in `USER_LOCATION_DISPLAY` in `gameDefaults.ts`.
  - The large store is not grown beyond 3 fields.

**Violations Found**: None.
**Remediation**: N/A.

**Ask-First items (CLAUDE.md "Boundaries")**. Both were **approved by the owner on 2026-10-19**:
1. **Modifying a shared component**: additive `heading` / `speed` / `timestamp` fields in `useGameStore` location objects (research R4).
2. **Modifying a shared component**: `buildMapHtml` is extracted from `WebMapView` into `utils/mapTemplate.ts`. This is behaviour-preserving and is needed for the E2E test (research R9). `RouteMapView` also uses `mapTemplate`. Preview mode stays untouched and is covered by the existing `mapTemplatePreviewMode.test.ts` plus a new assertion.

**Post-design re-check (after Phase 1)**: passed. The design adds no dependency, no backend change and no permission. Complexity is kept by moving per-frame work into the WebView and logic into pure modules.

## Project Structure

### Documentation (this feature)
```
city-mission-hub/specs/003-smooth-user-location/
├── spec.md                          # Feature specification (input)
├── plan.md                          # This file
├── research.md                      # Phase 0: decisions R1–R11
├── data-model.md                    # Phase 1: entities, state machines
├── contracts/
│   └── webview-user-location.md     # Phase 1: RN → WebView window API
├── quickstart.md                    # Phase 1: files, test commands, field test protocol
├── checklists/requirements.md       # Spec quality checklist
└── tasks.md                         # Phase 2 (/n-107-tasks, not created here)
```

### Source Code (repository root: `/Users/dslavec1/citiy-alert-project/city-alert`)
```
constants/
└── gameDefaults.ts                  # MOD: + USER_LOCATION_DISPLAY (tuning constants)
utils/
├── throttleLatest.ts                # NEW: leading + trailing latest-wins throttle
├── userLocationSmoothing.ts         # NEW: velocity-aided Kalman + snap/none/glide decision
├── userHeading.ts                   # NEW: course vs compass, EMA, gate, unwrap, cone width
├── mapUserLocationController.ts     # NEW: framework-free orchestration (live gating, inject)
├── userLocationLayer.ts             # NEW: generateUserLocationLayerJS() for the WebView
└── mapTemplate.ts                   # MOD: embed layer JS, + pane CSS, remove initial dot &
                                     #      updateUserLocation, popup distance from raw,
                                     #      + buildMapHtml() extracted from WebMapView
hooks/
└── useMapUserLocation.ts            # NEW: props/AppState/WebView ref → controller
services/
└── location.ts                      # MOD: + watchDeviceHeading()
store/
└── useGameStore.ts                  # MOD (additive): heading/speed/timestamp on location objects
components/
├── WebMapView.tsx                   # MOD: drop old throttle effect; use hook; 📍 → pushNow;
│                                    #      htmlContent → buildMapHtml()
└── GlobalMapView.tsx                # MOD: + isUserLocationLive prop (ACTIVE && on map screen)

__tests__/
├── fixtures/userLocation/           # NEW: recorded fix sequences (standing, walk, turn, gap, jump)
├── unit/utils/
│   ├── throttleLatest.test.ts           # NEW: TC-6, NFR-001
│   ├── userLocationSmoothing.test.ts    # NEW: TC-3, TC-4, TC-5, FR-003, dead-band
│   ├── userHeading.test.ts              # NEW: TC-8…TC-11, FR-011, unwrap
│   ├── userLocationLayer.test.ts        # NEW: TC-1, TC-2, TC-7, TC-12, FR-010a, NFR-003, zoom pause
│   └── mapTemplatePreviewMode.test.ts   # MOD: preview mode embeds no user-location layer
├── unit/store/
│   └── locationDisplayFields.test.ts    # NEW: TC-16 (gameplay fields unchanged, additive fields)
├── integration/
│   └── mapUserLocationFlow.test.ts      # NEW: controller + real layer JS in jsdom: TC-13…TC-15,
│                                        #      TC-17, TC-18, 📍 flow, NFR-001 message counts
└── e2e/
    └── mapUserLocation.test.ts          # NEW (opt-in RUN_MAP_E2E_TESTS): real Leaflet in Playwright
```

**Structure Decision**: a single mobile project (`city-alert`), using the existing flat `utils/`, `hooks/` and `services/` layout and the existing `__tests__/{unit,integration,e2e}` layout. No other repo changes.

## Phase 0: Outline & Research

Done. See [research.md](./research.md):

| # | Topic |
|---|-------|
| R1 | Split between RN and WebView |
| R2 | Throttle |
| R3 | Smoothing algorithm and starting values |
| R4 | Store fields |
| R5 | Compass |
| R6 | Visibility gating |
| R7 | WebView rendering and visual values |
| R8 | Testable controller |
| R9 | E2E approach |
| R10 | Follow-mode regression guard |
| R11 | Battery |

## Phase 1: Design & Contracts

Done:
- [data-model.md](./data-model.md): StoreLocation (extended), SmoothingState, HeadingState, messages, controller state machine, WebView layer state.
- [contracts/webview-user-location.md](./contracts/webview-user-location.md): `setUserLocation`, `setUserHeading`, `resetUserLocation`, and the ordering and frequency guarantees.
- [quickstart.md](./quickstart.md): file map, test commands, tuning table, field test protocol.

**Stack constitution update**: none needed. No new technology was introduced. `expo-location` is already listed implicitly through Expo, and the newly used `watchHeadingAsync` is part of it. No new commands except an opt-in env flag for one E2E file, which is documented in quickstart.md.

## Phase 2: Task Planning Approach
*Executed by `/n-107-tasks`, not here.*

**Task generation strategy** (tests are written with or before each unit; the user runs them):
0. **E2E feasibility spike (first task, gate for step 10)**:
   - Extract `buildMapHtml`.
   - Write a minimal opt-in Playwright check that loads the generated HTML in Chromium, with tile requests blocked via `page.route` and a `window.ReactNativeWebView` stub.
   - Assert that `window.map` and `window.mapInitialized` become ready.
   - The user runs it. If it fails, the E2E strategy (research R9) is revisited before any further E2E work.
1. **Setup**: `USER_LOCATION_DISPLAY` constants; recorded fixtures under `__tests__/fixtures/userLocation/`.
2. **Pure core [P]**: `throttleLatest`, `userLocationSmoothing` and `userHeading`, each with its unit test. They are independent files, so they can run in parallel.
3. **Data**: additive store fields plus `locationDisplayFields.test.ts`.
4. **WebView layer**: `userLocationLayer.ts` plus `userLocationLayer.test.ts` (jsdom + Leaflet stub + fake rAF).
5. **Template integration**:
   - In `mapTemplate.ts`, embed the layer, add the pane CSS, remove the initial dot and `updateUserLocation`, and change the popup distance to read from `raw`.
   - Extract `buildMapHtml`.
   - Extend `mapTemplatePreviewMode.test.ts`.
6. **Compass service**: `watchDeviceHeading` in `services/location.ts`.
7. **Orchestration**: `mapUserLocationController.ts`, then `useMapUserLocation.ts`.
8. **Wiring**:
   - In `WebMapView.tsx`, remove the old throttle effect, use the hook, and route the 📍 flow through `pushNow`.
   - In `GlobalMapView.tsx`, add the `isUserLocationLive` prop.
9. **Integration test**: `mapUserLocationFlow.test.ts`.
10. **E2E**: `mapUserLocation.test.ts` (opt-in).
11. **Conflict and regression checks**:
    - grep shows no remaining `updateUserLocation` callers.
    - The `RouteMapView` preview has no dot.
    - Non-geo missions are unchanged.
    - The follow-mode guard (TC-18) holds.
12. **Polish**: lint, a `docs/CHANGELOG.md` entry, and a note in `city-alert/docs/DOCUMENTATION.md` about the map location display.
13. **Field test** (manual, quickstart §4), then tune the constants.

**Ordering**: E2E spike → constants and fixtures → pure core [P] → store fields → layer → template → service → controller → hook → wiring → integration/E2E → polish → field test.

**Estimated output**: ~26–30 ordered tasks.

## Dependencies Analysis

### Prerequisites

| Dependency | Source | Status | Notes |
|------------|--------|--------|-------|
| `expo-location` `watchHeadingAsync` | installed ~19.0.7 | Available | Verified in `node_modules` (research R5) |
| Fused location with `speed`/`heading` | `services/location.ts` (`Accuracy.Highest`) | Available | Values currently dropped by the store; R4 keeps them |
| Playwright Chromium | `node_modules/playwright` | Available | Opt-in E2E only; needs the browser binary installed locally |
| Owner approval for the Ask-First items | CLAUDE.md | Approved 2026-10-19 | Store fields (R4) and the `buildMapHtml` extraction |
| Android + iOS devices for the field test | Team | Required for DoD | quickstart §4 |

### Provides (to other features)

| Output | Used By | Description |
|--------|---------|-------------|
| `throttleLatest` util | Any future injection throttling | Generic leading + trailing latest-wins throttle |
| `setUserLocation` / `setUserHeading` contract | A possible future follow/navigation mode (out of scope here) | Stable WebView API for the player position |
| `buildMapHtml` | Future map stories or E2E tests | Map HTML assembly that does not depend on React |
| heading/speed/timestamp on store locations | Analytics or diagnostics later | Display-only today |

---

## Work Streams

### Active Streams for This Feature

- [ ] [API] - none
- [x] [UI] - mobile map: WebView layer, template, hook, wiring
- [ ] [DB] - none
- [x] [TEST] - fixtures, unit, integration, E2E, field test
- [ ] [INFRA] - none
- [x] [INT] - RN ↔ WebView contract (controller ↔ layer)

### Stream Dependencies

- [UI] WebView layer and [UI] RN core (throttle, smoothing, heading) can run in parallel. The contract decouples them.
- [INT] (controller + wiring) depends on both.
- [TEST] integration and E2E depend on [INT]. Unit tests go along with each unit.

---

## Complexity Tracking

No constitution violations, so nothing to justify. Overall complexity: **HIGH** (> 500 LOC across multiple modules, a native sensor integration, and cross-boundary RN ↔ WebView behaviour).

---

## Use Case Specific NFRs

### Performance
| Requirement | Target | Measurement |
|-------------|--------|-------------|
| Position messages (NFR-001) | ≤ 1 per 2000 ms while live; 0 while not live | Integration test counts `inject` calls over a simulated 60 s walk |
| Heading messages (FR-011) | ≤ 4/s, only on > 5° change | Unit test with a 20 Hz synthetic compass stream |
| Animation smoothness (NFR-002) | No visible stutter on mid-range Android | Field test (quickstart §4.8) |
| Idle (NFR-003) | No rAF scheduled after a glide ends; no message for < 1 m changes | Unit test (rAF spy) + E2E |
| Battery (NFR-004) | Comparable to the current build over 1 h | Side-by-side field test (quickstart §4.9) |

---

## Acceptance Criteria

*BRD references: none (no BRD for this feature; requirements come from the spec's FR/NFR/TC).*
*Spec references use the spec's own IDs. Derived implementation details use `003-IMPL-xx`.*

### Glide and smoothing
- [FR-001] The dot is one persistent marker that glides to each new display position over ~1000 ms (TC-1).
- [FR-002] A new position mid-glide continues from the currently shown point without a jump (TC-2).
- [FR-003] Smoothing weights fixes by `accuracy²`. A more precise fix moves the dot more (unit test).
- [FR-004] Standing scatter within ~15 m is shown within a few metres of its mean. A straight walk lags ≤ ~3 s (TC-3, TC-4, recorded fixtures).
- [FR-005] Distance > 50 m or gap > 10 s results in an immediate snap (TC-5). Exactly 50 m or 10 000 ms still glides.
- [FR-007] A fix arriving inside the 2 s window is delivered when the window ends (TC-6).
- [003-IMPL-01] Display changes < 1 m produce no message (derived from NFR-003).

### Accuracy and direction
- [FR-008] The accuracy circle radius equals the reported accuracy and moves with the dot (TC-7).
- [FR-009] The cone uses GPS course above 1.0 m/s and drops back to the compass below 0.7 m/s (TC-8, TC-9).
- [FR-010] The cone width is 35/60/120/180° by precision. It rotates smoothly the short way. No calibration prompt (TC-10).
- [FR-010a] The beam starts at the dot centre, is ~36 px long and fades out. It sits in the pane at z 450, below task markers. The dot is drawn on top.
- [003-IMPL-02] Without a direction source, no cone is drawn and the dot still works (TC-11).
- [FR-011] Heading messages are ≤ 4/s and only sent on a change > 5°.
- ~~[FR-012] Grey after 30 s without a new position (TC-12)~~: withdrawn (spec R3-Q1).
- [FR-017] In landscape the cone points where the top of the screen points (compass corrected by screen rotation).

### Lifecycle and gameplay safety
- [FR-013] While a task or other screen is open, the game is paused, or the app is in the background, no position or heading injections are sent and the compass is unsubscribed (TC-13, TC-14).
- [FR-014] On return, the latest position is snapped immediately, then glides resume (TC-15).
- [FR-006] Gameplay reads only `latitude`/`longitude`/`accuracy`, with values identical to today. The popup distance uses the reported position (TC-16).
- [FR-015] Location updates never cause `setView`/`panTo`. Only 📍 recenters (TC-18).
- [FR-016] In non-geo missions and preview mode: no dot, circle, cone or compass (TC-17).
- [003-IMPL-03] There is no dot before the first real position (replaces the dot at the initial map centre).
- [003-IMPL-04] During animated zoom, the dot stays on its geographic position (spec edge case).
- [003-IMPL-05] The 📍 button routes the fresh fix through the smoothing rules (glide or snap) and recenters as today.

### Quality
- [NFR-001] Position message rate is not higher than today.
- [NFR-002] No animation work on the RN JS thread. Field test shows no stutter.
- [NFR-003] Idle when not moving or turning.
- [NFR-004] Battery is comparable (field test).
- [003-IMPL-06] Unit, integration and E2E suites pass with pristine output. Lint is clean for the changed files.

---
*Based on Constitution - See `../.ai_project_memory/constitution.md`*
