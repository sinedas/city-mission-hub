# Task screens redesign

Status 2026-11-01: design agreed in Storybook, nothing wired into the app yet. Backlog item 36 (`backlog.md`).

## Goal

Task screens should be **simple**: the player stands in the street, in a hurry, and needs the question, the answer field and one button. First make the frame **the same for every task type**, then change the look. The richer look (cover, bands) stays on the "showcase" screens: mission start, pause, mission end.

## Where to look (Storybook)

| Story | What |
|---|---|
| `Design/TaskTypes` | Solving every task type, current vs simple: text, hint confirm (1b), hint open (1c), Julius letter hint with the sheet / fullscreen switch (1d), text with picture, hint used (2b), wordle, chain, photo, order, audio, battleship, roulette, photo album |
| `Design/TaskScreens` | Start, start with several pictures, too far, done, done without picture, failed (attempts / timeout / gave up), failed without picture |
| `Task/MissionTask` | Any real task from the local `city-alert-data` in any phase (used as the "current" column) |
| `Mission/MissionPhotos` | New photo gallery (done and wired, see below) |

Mocks: `city-alert/components/task/design/` (`SimpleTaskMocks.tsx` solving, hint, result; `TaskScreenMocks.tsx` start; `Worksheet.tsx` rows of phones). Mocks are not used by the app.

## Decisions

Frame (all types):
- Status bar: ✕ (the only way back to the map) · one pill "⏱ time | 🏆 points" · "Pagalba" only when the task has a hint; after use it shows the cost ("−2") and reopens the same hint for free.
- Content always in this order: name → picture / sound → text → answer area → attempts line ("Bandymai: 1 iš 5 · kiekvienas bandymas −1 tšk.").
- One main action pinned at the bottom, label per type: "Pateikti atsakymą", "Fotografuoti", "Pasiimti N taškų" (battleship, roulette; wording not final, was "Išsigryninti"). Under it a quiet "Pasiduoti" where giving up exists. No "Žemėlapis" button (✕ does it).
- Photo album (matchmaker): no main action; a tap opens the photo fullscreen with its own "Pateikti / Atšaukti", as now.
- No grey card inside the white page; icons instead of emoji; task text keeps today's size (18 px, near black).
- Order / timepointer: picture with ‹ › and its number, numbered thumbnails 1–4 under it (same numbers as the list); swipe too.
- Wordle: colour legend under the tiles (green = letter and place right, yellow = letter elsewhere, grey = no such letter).

Hint:
- Confirm as a sheet over the dimmed task: "Pagalba kainuos 2 tšk. – už užduotį gausite ne daugiau kaip 3", one button "Rodyti pagalbą (−2 tšk.)", quiet "Ne, spręsime patys". Hint colour amber, so it is not confused with the green submit.
- Open hint as a sheet over the **undimmed** task (the task is read side by side, e.g. the Julius cipher table), max ~58–85 % height, content scrolls; a ⤢ / ⤡ switch turns the same sheet into full screen and back.

Start:
- No task counter ("5 iš 23"): circle missions are never fully done.
- Intro picture on top with ✕; several pictures change by themselves (as part of the story, every 5 s) and can be turned by hand (‹ ›, swipe, dots; a hand turn restarts the wait).
- A clear line "⏱ Užduočiai turėsite N min." with the points.
- Too far: the intro text waits; amber note with the distance; "Esu čia – patikslinti vietą" + disabled "Pradėti".

Done / failed:
- Simple white screen, no band: big icon, headline, task name, points ("+5 tšk."), correct answer card when failed, reward picture only when the task has its own (no stock trophy / alarm-clock / ✕ pictures), reward text, one button "Į žemėlapį".
- Failed in a **soft red** (light red disc, the map's failed red `#DC2626` for the icon, dark headline). Grey was rejected: on the map grey means "not attempted".
- Icon and headline by reason (`failureReason`): attempts → ✕ "Šįkart nepavyko"; timeout → crossed clock "Baigėsi laikas"; gave up (`null`) → flag "Užduotis praleista".
- Later maybe: a short "pop" of the check mark and points counting up on success.

Enlarge badge:
- Every picture that opens fullscreen on tap carries the same badge, bottom-right **on the picture** (`components/EnlargeHint.tsx`, `utils/containedInset.ts`). Not on the audio picture (a tap plays) and not on the photo album grid (a tap is choosing). Already in the photo gallery.
- To test on device: it can cover content that reaches the corner (wordle-like puzzles, e.g. Bernardinai task 6 "Pasaka"). Options: a per-task flag in the mission JSON, or hide it after the player has enlarged once.

Look per mission:
- A wizard look exists for start (`components/task/design/taskLooks.ts`: parchment, night ink, gold, serif titles). If adopted the tokens go into `MissionTheme` (`constants/missionTheme.ts`) so a mission can ship its own look. Not yet redone on the simple frame.

## Open questions

- Intro texts often say "Užduočiai atlikti turite 5 minutes." – now duplicated by the duration line; remove from the data later?
- Data bug: `city-alert-data/v1/tasks/soviets3.json` task 5 has `"startCarosel"` (typo), so its intro never shows.

- Open hint rework (2026-11-02, Storybook `Design/HintSheet`; wired the same day in `components/task/HintSheet.tsx`, the picture through `TaskZoomableImage fullWidth`; `hints.expand` / `hints.collapse` removed): the hint on a white sheet reads as more task text (same font and colour), and the task behind still responds (input, picture, ✕, Pagalba). Chosen direction A: the task dimmed and inert like the confirm step, a tap on it closes the hint (reopening is free); the hint in a light amber card; no ⤢ (sheet stops at 70 %, picture full screen on tap). Hints in the data: 108, 31 with a picture, half under 42 characters. "Juliaus laiškas" (soviets3) is the side-by-side case: under A the letter stays visible above the sheet, dimmed. Mock `components/task/design/HintSheetMocks.tsx`.

- Tall start pictures (2026-11-02, Storybook `Design/StartPicture`; A chosen and wired the same day in `ImageCarousel` `cover` via `coverFrameAspectRatio`: the first picture's shape, no taller than 4:5, the other pictures fill that frame cropped – no bars, so no background to choose; on the web the size comes from `Image.getSize`, as react-native-web's onLoad has none. No task has several start pictures today): the start screen crops every picture to 4:3, so 4:5 books (wizard missions) show 60 % of their height, 2:3 drawings (soviets3) 45 %. 38 of 238 start pictures are tall. Compared: A own shape up to 4:5 (cropped beyond), B whole picture in 4:3 with a blurred copy on the sides, C own shape up to square with blurred sides. Mock `components/task/design/StartPictureMocks.tsx`.

- Start pictures in 16:9 (wider than 3:2): shown whole since the start picture fix, but low; the user wants to redo them later (2026-11-02), nothing now.
- Battleship cells (2026-11-02): `width: '30%'` + `aspectRatio: 1` in a wrapping row came out 0 high on Android (thin grey lines; fine on the web). Now sized in pixels from the measured grid (`bombCellSize`, max 120). The matchmaker album tiles use the same percent + aspectRatio pattern (48.5 %, 4:3) and have not been reported; same fix if they ever collapse.

- Wordle colours (2026-11-02): 3c had moved the tiles to the mock colours (#16A34A / #EAB308 / #9CA3AF); back to the classic Wordle ones (#6aaa64 / #c9b458 / #787c7e), because the example picture in 14 task intros (`assets/images/lietuva.jpg`) is drawn in them.

- "Nuotrauka tikrinama" (2026-11-02, Storybook `Design/PhotoValidating`): B chosen and wired – `TaskValidatingScreen` on `TaskResultLayout` (new tone `pending`, `icon` may be `'spinner'` or null): the player's photo with a spinner on it, the spinner in a light green disc when the photo is gone (check resumed after a restart), pinned "Į žemėlapį" through the parent's `handleValidatingBackToMap`.

- "Info" on a finished task's marker (`app/reward/[taskId].tsx`, 2026-11-02): on the result frame (`TaskResultLayout`, no disc, no points), the task name as the title, the reward through `TaskRewardDisplay compactLayout` as on the done screen (it also shows a transformed reward image, the old screen did not), pinned "Į žemėlapį" = back. Storybook `Design/RewardInfo` with real mission data.
- Task clock (2026-11-02): ticks in `TaskClockPill`, so only the pill re-renders every second (`TaskLayout.clock.test.tsx`).

## Current code (what the plan touches)

- `components/task/TaskActiveScreen.tsx` switches on the type and renders an input inside `components/task/TaskLayout.tsx` (header with ✕, ?, points, timer; content block; coach marks).
- Each input draws its own answer area **and its own buttons** (submit / give up / map) and attempts line: `components/task/inputs/{TextAnswerInput,ChainInput,TimelineInput,TimePointerInput,TimePointerInputDrag,BombInput,MatchmakerInput}.tsx`, `components/task/{WordleInput,RouletteGame,PhotoValidationInput}.tsx`. That is where the differences come from (roulette "← Žemėlapis", battleship without give up, album without a main button).
- Start / done / failed: `components/task/{TaskStartScreen,TaskSuccessScreen,TaskFailedScreen}.tsx`; hint confirm `components/HintConfirmationModal.tsx`; hint screen `app/hint/...` (reads the store).

## Plan

1. **Unify the frame, look unchanged.** Done 2026-11-01 (device check pending): `components/task/TaskActions.tsx` – inputs call `useTaskActions({ main, onGiveUp, hideBackToMap, attempts, feedback })`, `TaskLayout` draws the block under the input; "Žemėlapis" always runs the same handler as ✕; inputs lost `onBack`. Small visible side effects: roulette "← Žemėlapis" lost the arrow, disabled roulette / bomb buttons use the common faded style, a lone "Žemėlapis" is full width, album and wordle feedback use the common yellow / red box, roulette buttons sit outside the wheel's padded scroll.
   Original: One shared actions component (main action, give up, back to map, attempts line) rendered by the frame; each input only provides its answer area and an action description (label, enabled, handler, can give up). Same buttons everywhere, nothing else visible changes.
2. **Small visible changes, one at a time:** actions pinned at the bottom; the same content order for all types; drop the "Žemėlapis" duplicate.
   - Done 2026-11-01: "Žemėlapis" dropped from every type; ✕ is the only way back (exploded bomb / lost roulette: ✕ fails / cashes out as before). "Pasiduoti" alone is full width.
   - Pinned actions, **Android only** (2026-11-01): `PIN_TASK_ACTIONS` in `components/task/TaskLayout.tsx` puts the buttons in a bar below the scroll, inside the `KeyboardAvoidingView`. iOS keeps them at the end of the scroll because there is no iOS build / Xcode to check the keyboard. To do on Android: text task, keyboard open – the bar sits above the keyboard and does not cover the answer field. To do when an iOS build exists: set `PIN_TASK_ACTIONS = true`, check the same, and revisit the extra scroll bottom padding (iOS 280 / Android 122), which predates the pinned bar.
   - Done 2026-11-01: status bar (✕ · points / time · hint) pinned at the top on every platform, so ✕ is always in reach once "Žemėlapis" is gone (the mock never scrolls it; the plan had missed it). Its new look (pill, "Pagalba") stays in step 3.
   - Done 2026-11-01: attempts line scrolls with the task right after the answer area (`TaskAnswerStatus`). Feedback ("Neteisingai. Liko bandymų…") sits in the button block right above the main action (`TaskActions`): found on Android that below the answer field it was hidden by the keyboard and the pinned bar after submitting. Same day, rest of the order: the task text shows whenever the task has one (roulette included; no roulette in the data has text today), and the order task's numbered pictures (`utils/orderTaskPictures.ts`) stand above the text in place of the task image (`TaskLayout` `media`), no longer in the answer area. Step 2 complete; next is step 3 (new look).
   - Done 2026-11-01: Android back on an active task behaves like ✕ (exploded bomb fails the task, lost roulette cashes out): `TaskActiveScreen` registers it, `app/task/[id].tsx` steps aside while the active task is shown. Until now it always went straight to the map.
3. **New look:** icons, no grey card, status pill, hint sheet, new start / done / failed screens, enlarge badges.
   Parts, one at a time: 3a status bar · 3b bottom buttons · 3c content (no grey card, icons) · 3d hint sheet · 3e done / failed · 3f start · 3g enlarge badges, order thumbnails, wordle legend.
   - 3a done 2026-11-02: round ✕ icon, pill "⏱ time | 🏆 points" (`components/task/TaskStatusPill.tsx`; time amber in the last 30 s, red at 0; points only when the task has no clock), "Pagalba" on the right only when the task has a hint, "−N" in amber after use (reopens free, as before), greyed out when no hints are left and this one was not bought. Clock logic moved to `hooks/useTaskTimeLeft.ts`; `components/TaskTimer.tsx` removed (no other user). The hint coach mark now points up-right at "Pagalba" with new LT / EN text.
   - 3b done 2026-11-02: main action as in the mock (icon + label, 54 high, rounded, faded when disabled): ✓ "Pateikti atsakymą", camera "Fotografuoti" / "Fotografuoti iš naujo", send "Siųsti", coin "Išsigryninti N tšk." (chosen over "Pasiimti N taškų"; roulette and battleship), exit "Palikti casino", → "Toliau" after the bomb. Emoji dropped from those labels. "Pasiduoti" is a quiet grey text link. Roulette no longer wraps itself in a nested scroll (left a gap above the button where the buttons are not pinned).
   - 3c done 2026-11-02 (active task screen only; start / done / failed / hint / reward keep the shared `taskStyles` until 3d–3f): no grey card, page padding 20, name left 24 px bold (mock; was centred 26), picture 4:3 rounded on light grey, text 18 / 24 near black, dashed camera slot for photo tasks, attempts line 15 px grey. Answer areas (`components/task/taskAnswerStyles.ts` for the shared input and order rows): 54-high rounded inputs; chain cells with their number; timeline / order rows with a green number badge, ⬆️⬇️ emoji replaced by chevron buttons (labelled "Perkelti aukščiau / žemiau"), ☰ by a drag icon; wordle tiles in the mock colours with an outlined empty row; battleship 3×3 square cells; roulette red / near-black colour buttons in sentence case; album 4:3 tiles. Emoji dropped from the roulette / battleship messages. The album lost its nested scroll too.
   - 3d done 2026-11-02: `components/task/HintSheet.tsx` (+ story `Task/HintSheet`, tests) drawn by `app/task/[id].tsx` over the active task. Confirm: dimmed task, "Reikia pagalbos?", "Pagalba kainuos N tšk. – už užduotį gausite ne daugiau kaip M.", amber "Rodyti pagalbą (−N tšk.)", quiet "Ne, spręsime patys" (or tap the dimmed task). Open: task not dimmed and still scrollable, sheet up to 70 % with the hint scrolling inside, ⤢ / ⤡ to full screen and back, picture opens fullscreen on tap, "Grįžti į užduotį". Android back closes the sheet first. Replaced `components/HintConfirmationModal.tsx` and the `/hint/[taskId]` screen (both removed).
   - 3e done 2026-11-02: `components/task/TaskResultLayout.tsx` shared by `TaskSuccessScreen` / `TaskFailedScreen` (+ rendering tests `TaskResultScreens.test.tsx`): ✕ top-left, 76 px disc (green ✓ / light red with the map's failed red icon), headline, task name, "+N tšk." pill on success, "Teisingas atsakymas" card on failure, timeline / order: pictures and the right order (`ResultCorrectOrder`, was duplicated), the task's own reward, pinned "Į žemėlapį". No stock trophy / clock / ✕ pictures any more. By reason: attempts ✕ "Šįkart nepavyko", timeout crossed clock "Baigėsi laikas", gave up red flag "Užduotis praleista" (chosen over neutral). "Pasiduoti" now sets its own reason `gaveUp` (was `attempts`); null (unknown, e.g. reopened) looks like attempts. Roulette keeps a line on what happened to the points. Storybook `Task/MissionTask` and `storybook:screenshot --failure` accept `gaveUp`.
   - 3f done 2026-11-02: `TaskStartScreen` view redone (location logic and analytics unchanged; + rendering tests `TaskStartScreen.view.test.tsx`): ✕ top-left on white, intro pictures (`ImageCarousel`: they change by themselves, ‹ › turn them and restart the wait, tap = fullscreen), name 26 px, grey row "⏱ Užduočiai turėsite N min." with the points (or "laikas neribojamas"), intro story at the place. Not at the place the story waits and a note says why: amber "Esate per toli: 1.4 km. Nueikite į vietą…", amber poor-GPS note, or grey "Nustatoma jūsų vieta…". Pinned footer: "Esu čia – patikslinti vietą" (neutral, when it helps) + "Pradėti užduotį" (play icon, faded while blocked). No "Žemėlapis" buttons, no counter. Intro pictures full width 4:3 (cover) with the dots on them; ✕ floats over the screen top-left (dark disc on the picture, stays in reach while the story scrolls), a plain top row when the task has no intro pictures.
   - 3g done 2026-11-02: enlarge badge (`components/EnlargeHint.tsx`, placed on the picture via `hooks/useContainedInset.ts`) on the task picture (not the sound picture), every `ImageCarousel` picture, `TaskZoomableImage` (hint, mission intro screens, archive) and the reward picture. `ImageCarousel`: ‹ › as icon discs, one-finger swipe (`PanResponder`, claimed only for clearly sideways drags; decision shared with `ZoomableImage` in `utils/swipeDirection.ts`), swipe in fullscreen too, tappable dots, `cover` variant (start screen); with `showNumbers` (order task, results) numbered thumbnails 1–N that turn to their picture (the green number on the big picture was dropped 2026-11-04: the thumbnails already show it; ‹ › and the enlarge badge stay). Wordle colour legend under the tiles once there is a guess. Tests: `ImageCarousel.view.test.tsx`, `swipeDirection.test.ts`, additions in the task / start screen tests.
   - Wordle stays as it was: no extra empty row for the next guess, no letters shown while typing (user, 2026-11-02).
   - Seen in Storybook: on Bernardinai task 6 "Pasaka" the badge covers the "S" in the puzzle's corner (the risk noted under "Enlarge badge"). Decision pending: per-task flag in the mission JSON, or hide the badge once the player has enlarged a picture.

After every step: Storybook `Design/TaskTypes` "current" column shows real tasks of every type, so a broken type is visible at once.

## Tests

Finding: most existing component tests for task screens do **not render** the components; they assert on local variables (`TaskActiveScreen.test.tsx`, `TaskFailedScreen.test.tsx`, `inputs/TextAnswerInput.test.tsx`, …). They would not catch a missing button or a wrong handler. Exceptions that really render: `ZoomableImage.test.tsx` (react-test-renderer + mocked react-native / gesture handler) – use it as the pattern.

Before step 1, write characterization tests per task type that render the input and assert what the player can do: which actions exist and their labels, when the main action is disabled, which callback each one calls (submit, give up, map), attempts text, feedback. They must pass before and after step 1 (same behaviour). Then extend them for steps 2–3. Pure logic goes into `utils/` with plain unit tests (as done for `utils/galleryPhotos.ts`, `utils/containedInset.ts`, `utils/missionLocationStatus.ts`).

Tests are written but run only when asked (network blocked, see the team notes).

Written 2026-11-01, all 61 pass on the current code: `__tests__/unit/components/task/TaskActiveScreen.actions.test.tsx` (every type through the real `TaskActiveScreen`: labels, disabled states, callbacks, ✕ special cases for exploded bomb / lost roulette) and `TaskActiveScreen.actions.android.test.tsx` (order task, drag variant). Shared mocks and queries: `__tests__/helpers/taskScreenHarness.tsx`. They must pass on today's code before step 1 starts.

## Done alongside (2026-11-01)

- Photo gallery redesigned and wired: `components/MissionPhotosView.tsx` (view), `components/PhotosGalleryView.tsx` (loads and shares), `utils/galleryPhotos.ts` (+ test), routes `app/game-photos/[id].tsx` and new `app/race-photos/[id].tsx` (race gallery no longer inline in the race history). Team filter chips, thumbnail strip, fullscreen with one-finger swipe / ‹ › and two-finger pinch (`ZoomableImage` got an optional `onSwipe`, + tests). Share link now carries the mission code. Device check pending.
- Mission start: location status line above the start button (`utils/missionLocationStatus.ts`, + test), replacing the notice at the end of the scroll.
