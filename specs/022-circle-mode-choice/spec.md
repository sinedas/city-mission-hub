# Circle mode choice (Ramus / Ekstremalus)

**Created**: 2026-12-09
**Status**: Code done and pushed, checked on a device (owner, 2026-12-11): app `fa30a19` + `28bf23b` (`prod2`), backend `11454ac` + `a9d5184` (`prod`; migrations 32 and 33 applied on Cloud SQL, bonus seen in the workspace, owner 2026-12-11), workspace `5fa76c6` + `0ed5483`. Left: `circleChoice` in `city-alert-data` for ona, tuskulenai, kaunas (owner); `longDescription` wording; open questions §7 5–7
**Priority**: Medium — player feedback on "Šv. Onos paslaptis"; no deadline
**Input**: "gavau atsiliepimą iš žaidėjų, kurie žaidė Onos paslaptį, kad norėtų ne shrinking circle, o fixed … galimybė pasirinkti … Ramus ir Ekstremalus … prie Ekstremalaus Siaurėjantis ratas (nuoroda į taisyklę), pradžia, pabaiga, +25% prie surinktų taškų … reik naujo property mission.json, nes reik backward compatibility, senos versijos veikia kaip veikė"

## 1. Goal

Some missions let the team choose how to play on the mission start screen:
- **Ramus**: the circle does not shrink, tasks in any order. This is the same game as `circleMode: "fixed"`, game timer included.
- **Ekstremalus**: the shrinking circle, start and finish places, and +25% on the points collected.

Missions: Šv. Onos paslaptis (`ona`), Tuskulėnų vaiduoklis, and Kaunas (`kaunas`, "Laikinoji sostinė"). Old app builds must play these missions exactly as today.

## 2. What exists today (checked in code, 2026-12-09)

**Circle mode**
- `circleMode?: 'shrinking' | 'fixed'`, unset means shrinking: `city-alert/services/dataSync.ts:53`, `types/gameTypes.ts:58`.
- One check decides it: `isFixedCircleMode(challenge)`, true only for `'fixed'` (`city-alert/utils/circleMode.ts:9`). An unknown value is played as shrinking.
- `fixed` only skips the circle-shrink interval and keeps `initialDiameter` (`store/useGameStore.ts:1401-1407`). The game timer runs as usual.
- The circle shrinks from `initialDiameter` to `finalDiameter`. Ona uses 2000 → 150 (`city-alert-data/v1/missions.json`, mission `ona`).

**Mission screen** (`app/challenge/[id].tsx`)
- `isFixedRoute = isFixedCircleMode(challenge || challengeData)` (`:155`). `challenge` (the missions.json entry) is preferred over the stored `challengeData`.
- `isFixedRoute` drives the start-screen rules card (circle row, start/finish) and the route map legend (`:679-689`).

**Circle intro step**
- `circle: true` sends Start to `/circle-intro` before the timer (`app/challenge/[id].tsx:286-297`). The before-team-name flow does the same (`app/challenge/before-team-name/[id].tsx:47`). Ona has `circle: true`.

**Points**
- Team points live only in the app (`teamPoints`).
- `endGame` adds the optional bonus (today: the remaining-time bonus, `pointsPerLeftMinutes`) and sends `totalPoints` once to the backend (`store/useGameStore.ts:302-366`).
- The backend stores `games.total_points` from that call only (`city-alert-backend/src/services/gameStatsService.ts:273`). Race leaderboards and the workspace read that column (`raceService.ts:466,624`, `workspaceService.js:157`). So a bonus applied in `endGame` reaches every ranking with **no backend change**.
- The end screen recomputes the time bonus for its breakdown (`app/challenge/end/[id].tsx:40-58`, `MissionResultView.tsx:53`).

**Restore**
- `challengeData` is in the persisted store (`store/useGameStore.ts:2288,2319`). A new store field must be added to `partialize` there too.

**Data tooling**
- `city-alert/scripts/format-data.js:31-70` has a fixed key list. It reports unknown keys, so a new mission key must be added there.

**Other repos** (not changed by this spec)
- Web: mission cards and the FAQ read `circleMode` (`city-alert-web/src/lib/missionMetaFromPublic.ts:69`).
- Manager: shows `circleMode` (`city-alert-manager/src/components/MissionInfoPanel.tsx:260`).
- Backend: `ticketMissions.ts:30` mentions fixed missions in a comment only.

**Prototype** (city-alert, uncommitted)
- `components/mission/design/CircleModeChoiceMocks.tsx`: `CircleModeChoiceHorizontal` with `placesStacked`, design B.
- `components/mission/design/CircleModeChoice.worksheet.stories.tsx`.
- An optional `modeChoice` slot in `components/mission/MissionStartScreen.tsx`.

**Not checked**
- Whether photo points scored after `endGame` are ever re-sent to the backend. This matters for §7 Q3.

## 3. Changes

### Data: `city-alert-data/v1/missions.json`

New optional key on a mission:

```json
"circleChoice": { "bonusPercent": 25 }
```

- Present: new builds show the choice.
- Absent: nothing changes.
- `circleMode` and `circle` stay as they are. Ona keeps no `circleMode` (shrinking) and `circle: true`, so **old builds keep playing Ona with the shrinking circle**. They ignore the unknown key.
- `circleChoice` only makes sense on a shrinking mission. The bundled-missions test rejects it together with `circleMode: "fixed"`.
- Applies per mission: add `circleChoice` (and `circle: true` where missing) to each chosen mission. Today `ona` and Tuskulėnų vaiduoklis are shrinking with `circle: true`; every current Kaunas mission is `fixed` (checked 2026-12-09), so a Kaunas mission must first be switched from `fixed` to shrinking (owner: fine, 2026-12-09). That edit changes the data, not only the key: remove `circleMode: "fixed"`, set `circle: true`, and set a real `finalDiameter` (Kaunas missions now have e.g. 800 → 795, which is effectively fixed). Old builds then play it with the shrinking circle.
- Each chosen mission's `longDescription`: replace the sentence "Žaidimo zona … ratu, kuris laikui bėgant traukiasi …". Old builds show the same text, so the new wording must stay true for them too (e.g. "Ekstremaliame režime ratas siaurėja"; wording by the owner).

### App: `city-alert` (`prod2`)

1. **Types.** Add `circleChoice?: { bonusPercent: number }` to `services/dataSync.ts`, `types/gameTypes.ts` and the `format-data.js` key list.
2. **Store.**
   - New `playMode: 'calm' | 'extreme' | null`. `null` = mission without a choice.
   - Set it when the game starts, clear it on reset, and add it to `partialize` so a cold-start restore keeps the mode.
3. **One helper** in `utils/circleMode.ts`: `isFixedCircleMode(challenge, playMode)` returns true for `circleMode === 'fixed'` or `playMode === 'calm'`. Use it at:
   - `useGameStore.ts:1402`, the circle interval;
   - `app/challenge/[id].tsx:155`, the screen and route map, with the store's `playMode` during an active game and the selected card before the start;
   - the circle intro checks (`[id].tsx:286`, `before-team-name/[id].tsx:47`). Ramus skips `/circle-intro`.
4. **Start screen.**
   - Move `CircleModeChoiceHorizontal` (design B) from `design/` into `components/mission/`. Its texts move into i18n keys in all locales (lt, en, pl, ru).
   - The `modeChoice` slot shows it when `circleChoice` is set and the game is not active.
   - With a choice, the rules card hides its circle, start and finish rows, because the cards carry them.
   - The selected card is screen state until Start; Start passes it to `start()`.
5. **Bonus.**
   - In `endGame`, when `playMode === 'extreme'`: `bonus = round(points × bonusPercent / 100)`, added to `teamPoints` before `totalPoints` is sent. Base points are the team points at that moment, before the time bonus (§5). Archive photos are out of scope (§6).
   - The end screen breakdown gets a line "Ekstremalus +X" next to the time bonus (`MissionResultView`).
6. **Analytics.** Add `playMode` to the game start / end PostHog events, so we see how many teams choose each mode. Find the event names when building.

### Stage 2: mode in the backend and workspace (2026-12-10)

Owner asked to store the chosen mode with the game.

- **Schema**: `docker/postgres-init/32-game-play-mode.sql` adds `games.play_mode` (`'calm' | 'extreme' | NULL`, CHECK). NULL = mission without a choice or an old build. Only a nullable column: the previous backend code keeps working. **Apply to Cloud SQL before the backend deploy**: the new code writes the column on every game start.
- **Backend**: optional `playMode` (`'calm'`, `'extreme'` or null) on `POST /v1/game/start` and `POST /v1/race/:raceCode/join` (a race creates its game there; `startGame` is not called). Any other value: 400. Stored in `createGame`. Not on `end`: the app's lazy retry (`_ensureGameId`) creates the game through `start`, so it carries the mode too.
- **App**: sends `playMode` in `startGame` (both the start and the lazy retry) and in `joinRace`; left out when null. `effectivePlayMode(challenge, playMode)` in `utils/circleMode.ts`: the choice counts only on a mission that offers it (same rule as `start()`).
- **Workspace**: `playMode` in the games list and game detail responses; shown as Ramus / Ekstremalus on the game detail and in the list.
- Old builds send nothing → NULL. Old backend + new app: the extra field is ignored.

**Built (stage 2, 2026-12-10, uncommitted):**
- Backend: `docker/postgres-init/32-game-play-mode.sql`; `validatePlayMode` / `PLAY_MODES` in `src/utils/requestValidators.ts`, used by `validateGameStartRequest` and `validateRaceJoinRequest` (`raceValidator.ts`); `createGame` writes `play_mode` (`gameStatsService.ts`); passed from `gameController.startGame` and `raceController.join`; `workspaceService.js` returns `playMode` in list and detail.
- App: `effectivePlayMode` in `utils/circleMode.ts` (also used by `start()`); `playMode` in `startGame` (start + `_ensureGameId`, `store/useGameStore.ts`) and in `joinRace` (`utils/commitMissionStart.ts`); request types in `services/gameStatsApi.ts`, `services/raceApi.ts`.
- Workspace: `Game.playMode`, `PLAY_MODE_LABELS` (`src/lib/api.ts`); label under the score in `GameDetail.tsx` and `GamesList.tsx`.
- Tests: backend unit (`requestValidators.test.js`, `raceValidator.test.js`) and integration `__tests__/integration/api/gamePlayMode.test.js` (start, join, end keeps it, CHECK constraint, workspace list/detail); app `circleMode.test.ts`, `gameCircleShrink.test.ts` (start + lazy retry send the mode), `commitMissionStartPlayMode.test.ts` (race join).
- Checks: backend `npm test` 534 passed, `typecheck` clean, `test:integration` 12 suites / 125 passed on the throw-away `city_alert_autotest` (network block); app `vitest` 200 files / 4506 passed offline (`hrefLinksValidation` left out), `tsc` 106 (baseline), eslint 0 errors; workspace `tsc` 0 errors, not run.
- Deploy order: apply migration 32 to Cloud SQL → deploy backend → app build. Old app builds keep working (NULL).

**Stage 2b: bonus points in the history (2026-12-10, owner):** migration 32 is applied on prod and the stage 2 backend is committed. The history needs the bonus itself, which cannot be derived from `total_points` (time bonus and late photo points get none), so:
- `docker/postgres-init/33-game-extreme-bonus-points.sql`: `games.extreme_bonus_points` (INTEGER ≥ 0, NULL). **Apply before the backend deploy**: the new `endGame` UPDATE writes it.
- Backend: optional `stats.extremeBonusPoints` (non-negative integer) on `POST /v1/game/:id/end`, written with the first end only; `GET /v1/games` returns `playMode` and `stats.extremeBonusPoints`; workspace list/detail return `extremeBonusPoints`.
- App: `endGame` sends `extremeBonusPoints` for Ekstremalus only. End screen: the bonus is a row after "Panaudotos pagalbos": label `missionEnd.extremeBonus` "Ekstremalus +{percent}%" (owner's choice), value "+31"; without a percent the label is `modeChoice.extreme`. The time bonus stays under the headline. History: the same row from `playMode` + `stats.extremeBonusPoints`; the percent comes from the mission list as it is now (`useHistoryMissionLookup`).
- Workspace: "Ekstremalus +31" under the score.
- Checks: backend unit 535, integration 133 passed (throw-away DB, network block), typecheck clean; app vitest 4510 passed offline, tsc 106, eslint 0 errors; workspace tsc 0, not run.

### Backend, workspace, web, manager

- **Backend and workspace:** no change in stage 1 (stage 2 above). `total_points` already includes the bonus. The mode itself is stored from stage 2.
- **Web:** the cards of these missions keep saying "shrinking" until the web is updated. Next step after the app: rewrite the description and FAQ per mission (Ona, Tuskulėnai, Kaunas), written by hand, so no shared mode key is needed. Follow-up in `specs/backlog.md`, next to the item about rewriting the shrinking-circle sentences.
- **Manager:** shows the new key under Info later; not needed.

### Built (2026-12-09, city-alert `prod2`, uncommitted)

- `utils/circleMode.ts`: `PlayMode`, `hasCircleChoice` (also rejects `circleMode: "fixed"` and a bad `bonusPercent`), `isFixedCircleMode(challenge, playMode)`, `getExtremeBonusPoints`.
- Store: `playMode` and `extremeBonusPoints` (both persisted), `setPlayMode`. The mission screen saves the mode before any intro screen; `start()` keeps it only when the mission has a choice; `reset()` clears both. `endGame` adds the bonus (on the points before the time bonus, once: a repeated `endGame` adds nothing) and sends the total.
- `components/mission/CircleModeChoice.tsx` (design B, i18n keys `modeChoice.*` in lt, en, pl, ru). `MissionStartScreen` `modeChoice` slot hides the circle, start and finish rows. `canShowModeChoice` in `missionStartRules.ts`.
- `app/challenge/[id].tsx`: selected card (default Ramus, Q1) drives the rules card, route map and circle intro (Ramus skips `/circle-intro` and the one after `before-team-name`).
- End screen: line `missionEnd.extremeBonus` (+X) in `MissionResultView`.
- Analytics: `play_mode` on `mission_started` (3 call sites). The app has no mission-end PostHog event, so the end half of §3.6 does not exist; the backend game row has the end.
- Types and `format-data.js` know `circleChoice`. `bundledMissions.test` checks it.
- Not done: `circleChoice` in `city-alert-data` for ona, tuskulenai, kaunas (owner; for `kaunas` also the data change in Q7); `longDescription` wording (Q5). `components/mission/design/CircleModeChoiceMocks.tsx` stays for the Storybook worksheet; it can go once the worksheet is not needed.
- Checks: `npx vitest run` offline with the network block: 192 files passed (the one test that fetches external links, `hrefLinksValidation`, left out); `tsc` same 107 errors as HEAD; eslint 0 errors on the touched files.

## 4. Tests

**Unit** (offline, vitest):
- `utils/circleMode`: fixed / calm / extreme / no choice.
- The bonus calculation, including rounding and 0 points.
- `bundledMissions.test`: rejects `circleChoice` together with `circleMode: "fixed"`.

**Integration** (`__tests__/integration/gameCircleShrink.test.ts`):
- A mission with `circleChoice` started as `calm` keeps its diameter, also after `killApp` / `openApp` (restore).
- Started as `extreme`, it shrinks.

**Component**: `MissionStartScreen.test`:
- The cards show only with `circleChoice`.
- They are hidden during an active game.
- With a choice, the rules card has no circle, start or finish rows.

**Device check** (new build, each mission with `circleChoice`; Ona first):
- Ramus: no circle intro, the circle stays the same size, the timer runs.
- Ekstremalus: circle intro, the circle shrinks; the end screen shows +25% and the race leaderboard has the same total.
- Kill and reopen the app mid-game: the mode is kept.
- An old build (store version) still plays the mission with the shrinking circle.
- Repeat for each mission with `circleChoice` (Ona, Tuskulėnai, Kaunas).

## 5. Decisions

- 2026-12-05: Ramus = `circleMode: "fixed"` behaviour, game timer included. Owner's correction.
- 2026-12-05: Ekstremalus card shows the shrinking circle (link opens `CircleIntroContent`), start, finish and +25%.
- 2026-12-09: design B chosen: horizontal cards. "Pradžia:" / "Pabaiga:" with the place on the next line inside the Ekstremalus card. Texts:
  - Ramus: "Fiksuotas užduočių ratas", "Užduotys atliekamos bet kokia tvarka".
  - Ekstremalus: "Siaurėjantis ratas", "+25% taškų".
- 2026-12-09: a new key in missions.json; `circleMode` is not changed. Old builds keep working as before (`docs/conventions.md:59`).
- 2026-12-09 (assumption): the key is `circleChoice: { bonusPercent }`, so the percentage is per mission and not hard-coded.
- 2026-12-09 (assumption): the bonus is counted on the team points at the end, without the time bonus, and once in `endGame`. Points that arrive after `endGame` (late photo validation) get no bonus, like the time bonus today. That is the same place as the time bonus, so races and the workspace get it without a backend change.
- 2026-12-09 (assumption): Ramus uses the mission's `initialDiameter` (Ona 2000 m) as the fixed circle.

## 6. Considered and not pursued

- `circleMode: "mix"`: old builds treat an unknown value as shrinking, which would happen to work. But web and manager compare the value with `"fixed"`, and the meaning of the existing key would change. A separate key is clearer.
- Adding the +25% to each task's points as it is scored: every result screen would show odd numbers, and late photos would need the same rule. Once at the end is simpler.
- Archive photos (`missingPhotosCount`, extra photos kept as raw material for matchmaker tasks): not enabled in Ona, Tuskulėnai or Kaunas, and not planned for current missions (owner, 2026-12-09); meant for the owner's own and foreign missions. Not designed here. If it is ever enabled together with `circleChoice`, decide first whether archive points count for the bonus. Note: archive points scored after `endGame` never reach `games.total_points` (`completeArchiveSlot` sends nothing).
- Storing the mode in the backend in stage 1: not needed for points. Done in stage 2.

## 7. Open questions

1. **Default card** (owner): which card is selected when the screen opens: Ramus, Ekstremalus or none (Start disabled until a choice)? *Recommended: Ramus preselected.* Players asked for it, and Ekstremalus becomes a deliberate choice.
2. **Races** (owner): can each team choose its own mode, or does the race have one mode for everyone? *Recommended: each team chooses; the +25% is the price of the harder mode.* One mode per race needs the creator's choice stored in the backend (schema change).
3. ~~Late photo points~~ Decided 2026-12-09 (checked in code): a late task photo reaches `total_points` through its task event (the sent total already includes the bonus) but gets no bonus itself, like the time bonus today. Archive photos: out of scope (§6).
4. ~~Mode in backend / workspace~~ Decided 2026-12-10 (owner: "šitą info reikia siųsti į mūsų backend", schema change OK): §3 "Stage 2".
5. **Story text** (owner): the new sentence for `longDescription` of each mission, true for old and new builds.
6. **Names** (owner): "Ramus" / "Ekstremalus" final? The heading above the cards ("Režimas")?
7. **Kaunas data** (owner, not blocking the app): mission `kaunas` (Laikinoji sostinė) gets the choice (2026-12-09). The owner edits its data himself: remove `circleMode: "fixed"`, `circle: true`, a real `finalDiameter` (now 1800 → 1799). Ramus keeps `initialDiameter`.

**Committed and checked (2026-12-11, owner):** stage 1 in `fa30a19`, stages 2 and 2b app part in `28bf23b` (city-alert `prod2`); backend `11454ac` (play mode) and `a9d5184` (bonus points) on `prod`; workspace `5fa76c6` and `0ed5483`; all pushed (local tracking refs, 2026-12-11). Checked on a device by the owner. Not done: `circleChoice` in `city-alert-data/v1/missions.json` (owner adds it), Kaunas data (§7 Q7).
