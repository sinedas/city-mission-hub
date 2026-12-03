# prod2 release — gaps after release (2026-12-03)

Audit of what is still open after the prod2 release (native Google maps + new design). Released code = branch `prod2` @ `3dcf561`; `reactmap` is 6 commits ahead (missions map, memory metrics, markers / covers: next release). Content checked on `city-alert-data` `origin/stage` @ `75a0adf` (fetched 2026-12-03). ✔ = re-checked by hand; the rest from the audit agent with its evidence.

## Check first

- ✔ **Which build is in the stores?** `prod2:app.config.js` is `1.0.61` / `161`; `1.0.62` / `162` exists only on `reactmap` (commit `a5d75ba`). If 162 was built from `reactmap`, the stores already have the missions map and memory metrics.

## Fix soon

| Item | Gap | Evidence |
|------|-----|----------|
| ~~013 / data~~ | **Resolved by data commit `75a0adf` (2026-12-02):** remote `v1/missions.json` now has `london_pl/ru` and `bernardinai_wizard_pl/ru` with `active: false`, `activeFromBuild: 161`, so builds ≥ 161 show them (`utils/missionVisibility.ts`). Their tasks are bundled (not in `remoteMissions`). | data `origin/stage` re-checked 2026-12-03 |
| ✔ 011-14i | `appUpdate` never raised for prod2 (still so in `75a0adf`): `minBuild 140`, `recommendedBuild 146` on both platforms, so no one is asked to update. | data `stage:url.json` |
| ✔ 011-14b / 013 | "What's new" has no language fallback: `highlights[language] ?? []`, `url.json` has only `lt` / `en` → PL/RU players see nothing. Should follow the language fallback chain. | `prod2:utils/appUpdate.ts` `getUpdateHighlights` |
| ✔ 013 S2-6 | `bernardinai_wizard_pl` / `_ru` are `locked: true`, in the bundled list and in the remote list (`75a0adf`); the spec says PL/RU free while testing (`london_pl/ru` are unlocked). | `prod2:config/missions.json`; data `origin/stage:v1/missions.json` |
| ✔ 005-13 | Config comment says a missing iOS key falls back to Apple Maps (wrong: it crashes); a missing Maps key still does not fail the build. | `prod2:app.config.js:50-55` |
| 005-35 | Backend still returns the board-only `totalEligible` when it injects the test account's row; the app guard (`Math.max`) hides it. | backend `src/services/gameStatsService.ts:926-951`; `prod2:components/MissionResultView.tsx:221-226` |

## Device checks still to do (code is in prod2)

- Map (005): 4c badge size / taps / iOS; 6e custom dot (sizes, glide, cone, compass stop); 6g tap on a badge under the dot; 41 satellite button; 17a hidden map freeze; 7.1 no persist write per GPS fix; 44 route preview → satellite, no jump to 0,0; 15 ⚡ Active 0 while paused; 19 iOS staging / production build.
- Screens (005): 26 task sheet (Android back closes it); 31 game menu drawer, pause, end; 34 pop navigation; 37 user info drawer; 38 "Įvesti kodą"; 39 keyboard strip / wordle on Android; 42 history.
- 005-43 location permission: iOS deny → settings → back; Android deny twice; Android approximate; "allow once".
- Task screens: pinned buttons on iOS with the keyboard open; enlarge badge covers the "S" on Bernardinai task 6 (decision pending). Story screens: never checked on a device.
- 011: 9 race code keyboard (7 boxes, narrow phone); 14c / 14d update screens (back, iOS, return from the store).
- 011-16 / 004: R8 is on; the on/off staging comparison (TC-1…10) and Play Console checks (TC-11, 12) are not recorded.

## Open work (not in prod2, by decision or not started)

- 005-4d route legend still the old icon; 4f not-attempted badge colour undecided (`#475569`); 5 muted base map not chosen (`MAP_BASE_STYLE = 'google'`).
- 005-30a circle explainer recreates the route map on every open; 30b memory measurement (spec 017 covers it on `reactmap`).
- 005-17 map mounted at opacity 0 behind every in-game screen.
- 005-43 rest: in-game banner when permission is lost, iOS precise-off detection, explained first request.
- 005-12 / 20 "stale good fix" rule undecided.
- 005-21 unused imports in `app/challenge/[id].tsx`; 21a web target still present; 29 / 31 five unused HUD styles and two menu looks still in the code.
- Story screens: extra photos intro keeps the old look (`app/after-team-name.tsx`).
- Integration / e2e tests for the map UI (review §7).

## Backlog text to correct (stale)

- 005 "TEMP `[badge]` logs": gone from prod2 → tick.
- 005-14: `DEFAULT_PLATFORM: both` restored; the `reactmap` trigger now serves the next-release branch → rewrite.
- 005-4e done (40 dp canvas). 005-41 says `MAP_BASE_STYLE` "now muted": code has `'google'`.
- 005-2, 6f obsolete (`PLAYER_INDICATOR = 'custom'` turns Google's layer off). 005-26 plural point fixed. 005-20 only the stale-fix rule left. 005-23 covered by hub `docs/architecture.md`.
- **005-28 (swipe up) and 005-32 (keep awake) are ticked but not built.**
- 005-36, `task-screens-redesign.md` and `mission-story-screens.md` headers say "not wired" / "pinned on Android only": steps 1–3g and 1–4 are wired, buttons pinned on iOS too.
- Tests still marked "written, not run": `gameStatePersistence`, `integration/gameStateSaveOnChange` (7.1), `mapNavigation` (34), `gameMenuSummary` (31), `UserInfoDrawer`, `GameMenuDrawer` (37), `KeyboardFrame`, `useKeepFocusedInputVisible` (39), `gpsDiagnostics` (10a).

## Not visible from the repo

Maps key restrictions / SHA-1 (005-18, reported done 2026-11-04); Cloudflare Pages build settings (data CI does not gate the deploy); `SENTRY_AUTH_TOKEN` in EAS; Maps billing; GCS lifecycle and Cloud Run env (011-6 / 7).

About 45 checked items are fully done in prod2 (005: 1, 3, 8–11, 15, 16, 18, 22, 25, 34, 40, 4a, 4b, 4e, 6a–6d; task screens 1–3g; story screens 1–4; 011: 9–12, 14a–14f, 14h, 15, 17, 18; 013 app side).
