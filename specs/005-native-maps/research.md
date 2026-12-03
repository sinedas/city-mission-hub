# 005 Native Maps — Research

**Status**: Done — released in prod2 (native Google maps, task markers / sheet, game menu, new task and story screens). Leftovers (fixes, ideas, decisions, device checks) moved to [021](../021-prod2-follow-ups/spec.md); gap audit: [prod2-gaps.md](prod2-gaps.md). (status updated 2026-12-03)

Migration of the in-game and route-preview maps in `city-alert` from Leaflet-in-WebView
to `react-native-maps` 1.20.1 (Google provider). Work branch `reactmap`; base `prod`.
Work list: [backlog.md](./backlog.md).

## Documents

| File | Topic |
|---|---|
| [research-reactmap-review.md](./research-reactmap-review.md) | Branch review: inventory, findings, Leaflet parity, performance, tests, release checklist |
| [research-task-markers.md](./research-task-markers.md) | Why task markers are hard to see; contrast table; badge / pin / enhanced variants; palette; `customMapStyle` |
| [research-player-location.md](./research-player-location.md) | Google blue dot behaviour per platform; custom dot options; spec 003 reuse map |
| [research-custom-player-dot.md](./research-custom-player-dot.md) | External evidence on custom location markers; recommended design; device validation plan; §8 movement smoothness as implemented |
| [research-google-maps-sdk.md](./research-google-maps-sdk.md) | Whether a Maps SDK upgrade changes the blue dot (it does not) |
| [research-task-start-distance.md](./research-task-start-distance.md) | Task start distance and accuracy rules, `prod` vs `reactmap` (rules + scenarios) |

Earlier context in `city-alert/docs/ai/agent-work-files/`: `native-maps-migration-plan.md`,
`map_migration.MD` (API keys), `location_migration.MD`; original analysis
`city-alert/plans/ideas/map_migration.md`.

## Decisions so far

### D1. Base map type `standard`
- **Decision**: `mapType="standard"` on both native maps.
- **Rationale**: on `hybrid` (satellite) the task markers drown; the user preferred standard after a device test.
- **Alternatives**: `hybrid` (buildings visible at zoom 15, markers unreadable).

### D2. Google's blue dot cannot be enlarged
- **Decision**: no SDK upgrade for visual reasons.
- **Rationale**: neither Google SDK exposes size/style for the My Location layer; on Android the dot is drawn by Play services regardless of SDK version; iOS is pinned to GoogleMaps 8.4.0 by react-native-maps 1.20.1. The reference app's wedge follows the compass (verified on device), so it is a custom marker or another map library, not the stock dot.
- **Alternatives**: bump `play-services-maps` via a config plugin (maintenance only; `playServicesVersion` 19.x/20.x breaks the build).

### D3. Bigger dot + compass cone = own marker (implemented 2026-10-27, device check pending)
- **Direction**: image-only marker (`icon` on iOS), native `rotation` + `flat` for heading, `<Circle>` for accuracy, expo-location as the only feed, Android native glide, iOS smoothed steps first. Behind a `'google' | 'custom'` switch; Google dot stays default until device validation passes.
- **Rationale**: reported marker flicker/blank issues involve custom child views + `tracksViewChanges`; image-only markers avoid that path.
- **Open**: iOS glide approach; Android marker swallows map taps (product decision).

### D4. Task marker design: badge (decided 2026-10-27)
- **Direction**: user prefers **badge**, possibly **pin** (Storybook `Map/TaskMarkerGallery`). Proposed palette from `research-task-markers.md` §5.
- **Open**: render as SVG child view vs pre-rendered images (see D3 rationale); muted `customMapStyle` because `showsPointsOfInterest` is iOS-only.
- **Decided 2026-10-26**: the next task is marked by colour only (yellow `started`), no larger size. If pre-rendered images are used, that is 18 images (6 statuses × 3 icons), each at @1x/@2x/@3x.

### D5. Interaction fixes (done)
- Task markers above other markers (`zIndex`); task sheet switches on one tap (no backdrop); recenter button centres on the blue dot without a fresh GPS request; Android My Location interval 1000 ms; our white ring around the dot removed.

### D6. Location source for gameplay decisions (proposal — user still deciding)
- **Current state**: one store value (`lastKnownGoodLocation || lastKnownLocation`) fed by two sources in turn — Google `onUserLocationChange` and expo `watchPositionAsync` — first one per 900 ms wins (`store/useGameStore.ts` `updateLocationFromGPS`). Task start: `components/task/TaskStartScreen.tsx` (`distance <= LOCATION_CHECK_DEFAULTS.distance` `:190`, accuracy gate `taskStartMaxAccuracy` 30 m `:226-229`, manual "I'm here" one-shot fix with tolerance `:123-137`). Mission start distance: `app/challenge/[id].tsx` `isTooFarToStart`.
- **User's direction**: UX first — keep both sources and allow starting a task if **at least one** source qualifies; a player must not be blocked for technical reasons.
- **Proposed rule**: store each source separately (`google`, `expo`: coords, accuracy, timestamp). Unlock if any source is (1) fresh — age ≤ ~15 s, (2) accurate — `accuracy ≤ taskStartMaxAccuracy`, (3) close — `distance ≤ LOCATION_CHECK_DEFAULTS.distance`. Manual "I'm here" stays a third source. Displayed distance = nearest fresh+accurate source; "GPS accuracy poor" only if every fresh source is poor. Analytics records which source unlocked.
- **Scope options**: task start (yes); mission start distance check (proposed, open); dead zone unaffected (it compares task positions with the circle, not the player).
- **Notes**: the Google source only exists while the map is mounted with `showsUserLocation` (today the map stays mounted behind other screens; gating it on PAUSED would leave expo only, acceptable). Touches `useGameStore` (shared — needs approval). Complexity MEDIUM.
- **Open questions**: freshness window (15 s?); apply to mission start too?
- **Alternative considered**: single source = expo-location for all decisions, Google dot display-only (simpler, testable; risk: expo watch stalls indoors while the Google dot keeps moving — see `services/location.ts:37-38`). Measure both streams first (backlog: location diagnostics).

