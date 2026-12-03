# Mission story screens redesign

Status 2026-11-02: wired (plan steps 1–4 done); device check pending. Follows the task screens redesign (`task-screens-redesign.md`).

## Screens

| Screen | Route | When |
|---|---|---|
| Before the team name | `app/challenge/before-team-name/[id].tsx` | `challenge.beforeTeamName`, before the mission clock starts |
| Team name | `app/team-name-intro.tsx` | `challenge.teamName`; input, its own clock and points, done / out of time states |
| After the team name | `app/after-team-name.tsx` | `challenge.afterTeamName` (and / or the extra photos intro) |
| Mission end, before the results | `app/challenge/end-intro/[id].tsx` | `challenge.endPage` |

## Where to look (Storybook)

`Design/MissionStoryScreens` (`components/mission/design/MissionStoryScreens.worksheet.stories.tsx`, mocks in `MissionStoryMocks.tsx`). "Dabartinis" columns render the real route screens fed with `vilnius_kuprine` (the one mission with all four pages) from the local `city-alert-data`; the Storybook router mock got `setMockSearchParams` for the `id` param.

## Proposal

Story pages (before / after the team name, mission end): the language of the mission start and end screens.
- Picture across the full width (4:3, cover) with the mission name and the page title on its lower edge, text shadow only: no scrim, as on the mission start screen (`missionTheme` `scrimOpacity: 0`); the scrim's upper edge showed as a dark band at ~60 % of the picture.
- Without a picture a green band carries the title, like the pause screen.
- Story text 18 / 26, empty lines stay gaps; no grey card.
- One pinned action that says where it leads: "Toliau" (before), "Į žemėlapį" (after; "Toliau" when the photo album intro follows), "Žiūrėti rezultatus" (end).
- ✕ on the picture only before the mission starts (goes back to the mission without starting it); after the team name and at the end there is nowhere to go back to.

Team name: the task frame.
- ✕ (skip, the game picks a name, as today), pill "⏱ time | 🏆 points" (amber in the last 30 s), title, story, the task answer input, pinned "Patvirtinti pavadinimą" (faded while empty).
- Done: like a done task – green disc, "Komanda pasiruošusi", "+2 tšk.", the name in a card as typed (no CAPS, no stock trophy picture).
- Out of time: like a timed-out task – crossed clock on a light red disc, "Baigėsi laikas", why the game picked a name, the given name in a grey card.

## Decisions (2026-11-02)

- Team name ✕ skips right away, as today (the game picks a name).
- Labels "Į žemėlapį" / "Žiūrėti rezultatus" instead of "Toliau", agreed; done title "Komanda pasiruošusi" (replaced "Komanda paruošta!", a calque).
- Mission look (wizard / fairy colours via `MissionTheme`): not now, standard look only.

## Plan (agreed 2026-11-02; done 2026-11-02)

1. **Characterization tests first**, rendering the current route screens (pattern: `__tests__/unit/components/task/TaskStartScreen.view.test.tsx`, shared mocks `__tests__/helpers/taskScreenHarness.tsx`). Pin what the player can do and where it leads: before team name "Toliau" (circle intro vs `commitMissionStart`) and ✕ (back to the mission, no start); team name submit (points, `logTaskEvent`, next route `/after-team-name` or `/`), ✕ = skip with an auto name, timeout; after team name: the afterTeamName step then the extra photos intro step, last button to the map; end intro: `markEndIntroSeen` then `/challenge/end/{code}`. Android back on each.
   Done 2026-11-02: `__tests__/unit/app/{BeforeTeamName,TeamName,AfterTeamName,EndIntro}Screen.test.tsx`, 62 pass on the current screens; a mutation per screen (circle intro, skip points, next route, album step, `markEndIntroSeen`) is caught. Button labels sit in constants at the top of each file, so the renames in step 2–3 are one line each. Harness got `setSearchParams` and `useGameStore.setState`.
2. **One story page component** for the three story pages (hero picture with title, green band without a picture, pinned action), labels as decided.
   Done: `components/mission/StoryPage.tsx` (+ `StoryPageFooter` under the extra photos intro). Mission name above the title; the before page keeps the mission cover (`beforeTeamName.image` still unused); a picture that is loading keeps its place, one that fails gives way to the band. End page band icon `flag-checkered`.
3. **Team name screen** on the task frame (status bar with ✕ and the pill, answer input style, pinned "Patvirtinti pavadinimą"); done / timeout on the task result look (`TaskResultLayout` style). Name entry, points, clock and backend logging unchanged.
   Done: status bar extracted from `TaskLayout` into `components/task/TaskStatusBar.tsx`; `TaskResultLayout` got `next` (where ✕ and the button lead) and `ResultCard` (green / grey). Pinned on Android only (`PIN_TASK_ACTIONS`), as the task screens. "Patvirtinti pavadinimą" is disabled until a name is typed (the keyboard's done key submits too). The store keeps the name in capitals; the result card shows it as typed. Result button: "Į žemėlapį", or "Toliau" when the photo album intro follows. Fixed: the timeout keeps a typed name; points are added once, after saving; Android back on the done / timeout screen goes on instead of logging a skip.
4. After each step: Storybook `Design/MissionStoryScreens` "Dabartinis" columns show the wired screens; run tests, lint, tsc.
   Done: 69 tests in `__tests__/unit/app/` (mutation-checked); unit + integration suite green except `gameAnalyticsLocation` / `gameStatePersistence`, which fail on the `__DEV__` location-check toggle from commit 3e, unrelated. tsc clean for the changed files; lint shows only old `useMemo` deps warnings.

## Open

- Device check (Android; iOS: team name button stays in the scroll until the pinned bar is checked on iOS).
- Extra photos intro (second step after the team name) keeps its old look (grey card, small picture); only its button is the new pinned one.
- Story pictures are cropped 4:3 and no longer enlarge on tap (the old pages used the zoomable task image).

- Data: the team name text repeats the time and points now shown in the pill ("Užduotis verta 2 taškų, o atlikti ją turite 4 minutes.").
