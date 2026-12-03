# prod2 follow-ups (after native maps and the new design)

**Created**: 2026-12-03
**Status**: Open list. Nothing started from here; items found fixed get ✅ with a date; 💡 = idea, not planned.
**Priority**: Medium (prod2 is live and works; these are fixes, clean-up, ideas and device checks)
**Input**: "005 was very big; better a separate spec with the things to fix — some already fixed, some are new ideas (e.g. keep the screen awake during a game)."

## 1. Goal

Spec 005 (Leaflet → Google maps, new task / story screens) is released in prod2 and closed. What is left of it lives here as one short list, so it can be done item by item and ticked off. Source: [`005-native-maps/prod2-gaps.md`](../005-native-maps/prod2-gaps.md) and the 005 backlog (item numbers kept, e.g. 005-17). State checked in code on `reactmap` and the working tree, 2026-12-03: none of them fixed there yet; mark anything fixed on another machine.

## 2. Fixes

| | Item | What | Where |
|---|------|------|-------|
| ⬜ | 005-13 | Comment says a missing iOS Maps key falls back to Apple Maps — it crashes; a missing key should fail the build | `app.config.js:53`, `:55`, `:77` |
| ⬜ | 005-35 | Backend returns the board-only `totalEligible` when it injects the test account's row (app hides it with `Math.max`) | backend `src/services/gameStatsService.ts:926-951`; `components/MissionResultView.tsx:221-226` |
| ⬜ | 005-17 | Map stays mounted at opacity 0 behind every in-game screen (memory, GPU) | `components/GlobalMapView.tsx:71`, `:192` |
| ⬜ | 005-30a | Circle explainer replaces the route map, so the map is recreated on every open | `app/challenge/[id].tsx` |
| ⬜ | Story | Extra photos intro keeps the old look | `app/after-team-name.tsx:106` (`ArchivePhotoIntro`) |

## 3. New ideas

| | Item | What | Note |
|---|------|------|------|
| ⬜ | 005-32 | Keep the screen awake during a game | `expo-keep-awake` (`useKeepAwake` while `gameStatus` is playing). New dependency: ask first. Was ticked in the 005 backlog but never built |
| ⬜ | 005-28 | Swipe up on the task sheet to open the task | no gesture in `TaskMarkerSheet` / `TaskMarkerCallout`. Was ticked but never built |
| 💡 | 005-43 | Show on the game map when location is gone mid-game (location switch turned off, "only this time" permission expired); today the player learns it when opening a task (`TaskStartScreen.tsx:73-81`). The app does not check `hasServicesEnabledAsync` | Idea only, not planned (2026-12-03): rare, not blocking |

## 4. Decisions to make

| | Item | Question |
|---|------|----------|
| ⬜ | 005-4f | Not-attempted badge colour: keep `#475569` or white / white ring (`Map/TaskMarkerGallery`) |
| ⬜ | 005-5 | Base map: `google` (now) or `muted` (`MAP_BASE_STYLE`, `constants/gameDefaults.ts:226`) |
| ⬜ | 005-4d | Route legend: old SVG icon → badge (`MarkerLegendIcon`, `app/challenge/[id].tsx:674`) |
| ⬜ | 005-12 / 20 | "Stale good fix" rule for the player position |
| ⬜ | Task screens | Enlarge badge covers the "S" on Bernardinai task 6 |
| ⬜ | 005-43 | iOS "precise location off": expo-location cannot detect it (fixes of 1–3 km); a native module, or accept it |

## 5. Clean-up

| | Item | What |
|---|------|------|
| ⬜ | 005-21 | Unused imports `ScrollView`, `Alert`, `STYLES` in `app/challenge/[id].tsx:3`, `:5` |
| ⬜ | 005-21a | Web target still present (`package.json` "web", `app.config.js` `web:`, `components/Native*MapView.web.tsx`) |
| ⬜ | 005-29 / 31 | Five unused HUD styles and two menu looks (`MAP_HUD_STYLE = 'outlined'`) |
| ⬜ | Tests | Run the tests marked "written, not run": `gameStatePersistence`, `integration/gameStateSaveOnChange`, `mapNavigation`, `gameMenuSummary`, `UserInfoDrawer`, `GameMenuDrawer`, `KeyboardFrame`, `useKeepFocusedInputVisible`, `gpsDiagnostics` |
| ⬜ | Tests | Integration / e2e for the map UI (005 review §7) |

## 6. Device checks

Code is in prod2; tick when seen working on a phone.

| | Item | Check |
|---|------|-------|
| ⬜ | 005-4c | Badge size 40 dp, taps, iOS |
| ⬜ | 005-6e / 6g | Own player dot: sizes, glide, cone, compass stop; tap on a badge under the dot |
| ⬜ | 005-41 / 44 | Satellite button; route preview → satellite, no jump to 0,0 |
| ⬜ | 005-17a / 7.1 / 15 | Hidden map freeze; no persist write per GPS fix; ⚡ Active 0 while paused |
| ⬜ | 005-19 | iOS staging / production build |
| ⬜ | 005-26 / 31 / 34 / 37 | Task sheet (Android back closes it); game menu, pause, end; pop navigation; user info drawer |
| ⬜ | 005-38 / 39 / 42 | "Įvesti kodą"; keyboard strip / wordle on Android; history |
| ⬜ | 005-43 | iOS deny → settings → back; Android deny twice; approximate; "allow once" |
| ⬜ | Task screens | Pinned buttons on iOS with the keyboard open |
| ⬜ | Story screens | Never checked on a device |

## 7. Decisions

- 2026-12-03: 005 closed as released; leftovers moved here (user).
- 2026-12-03: the location permission is asked **at app start** and stays so — location is core to the game (user). Refused → asked again from the mission / task start screen; blocked or approximate → app settings (built in prod2). Moving the first request to the mission start screen is rejected.
- 2026-12-03: the in-game "location gone" banner stays an idea, not planned (user).

## 8. Built

Nothing yet.
