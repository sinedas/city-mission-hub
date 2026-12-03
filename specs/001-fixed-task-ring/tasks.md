# Tasks: Fixed Task Ring — Remove Start/Finish Positioning

**Input**: Design documents from `city-mission-hub/specs/001-fixed-task-ring/` (spec.md, plan.md)
**Prerequisites**: plan.md (required), spec.md (required)

## Format: `[ID] [STREAM] [P?] Description`
- **[STREAM]**: Work stream tag from plan.md ([UI], [DB], [TEST])
- **[P]**: Can run in parallel (different files, no dependencies within same stream)
- Repo root: `/Users/dslavec1/citiy-alert-project`

## Path Conventions
- `city-alert-data/v1/missions.json` — content source of truth
- `city-alert-tools/missiontools/generate_public_missions.py` — generation script
- `city-alert-web/` — Next.js frontend (`src/components/`, `src/config/`, `src/i18n/messages/`)

---

## Phase 1: Setup

- [x] T001 [DB] Read current `details`/`start`/`finish` values for all 11 fixed-ring missions (`kaunas_kuprine`, `kaunas_fairy_en`, `kauno_burtininkas`, `kaunas_wizard_en`, `vilnius_kuprine`, `vilnius_fairy_en`, `bernardinu_burtininkas`, `bernardinai_wizard_en`, `trakai_kuprine`, `traku_burtininkas`, `zveryno_burtininkas`) in `city-alert-data/v1/missions.json` and list which already have `details` set vs. missing, to scope T002. Found: only `bernardinai_wizard_en` had `details`; also found authoritative landmark lists in `city-alert-web/src/config/*Route` exports (e.g. `burtininkoLagaminasRoute`, `kaunoBurtininkasRoute`, `trakuBurtininkasRoute`, `zverynoBurtininkasRoute`, `kaunasWizardEnRoute`) already published on each mission's landing page — used as the source for T002 instead of guessing locations.

## Phase 2: Foundational (blocking prerequisites)

- [x] T002 [DB] Add/update the `details` field (fixed task locations + "start anywhere, any order" statement, LT for LT-suffixed codes and EN for `_en`-suffixed codes) for all 11 fixed-ring missions in `city-alert-data/v1/missions.json`, using each mission's own published `*Route` landmark list from its `city-alert-web` landing page content file as the location source; keep existing `start` value as the recommended starting point for each mission {001-IMPL-01}
- [x] T003 [DB] Update `city-alert-tools/missiontools/generate_public_missions.py` (around line 155, alongside the existing `"start"`/`"finish"` passthrough) to include `"details": mission.get("details", "")` in the generated mission dict {001-IMPL-02}
- [x] T004 [DB] Run `python city-alert-tools/missiontools/generate_public_missions.py` and `python city-alert-tools/missiontools/generate_public_mission.py --mission <code>` (per fixed-ring mission) to regenerate `city-alert-web/public/missions/public_missions_lt.json`, `public_missions_en.json`, and the 11 per-mission `{code}.json` files so `details` is present in generated output. Note: regenerating the combined files also dropped stale embedded `tasks` arrays that had drifted from the script's current `include_tasks=False` default for combined files (per-mission files remain the source of truth for map tasks, per `loadPublicMission.ts` / script docstring) — verified this is expected/safe, not a regression.
- [x] T005 [UI] Add shared i18n labels for the new "recommended start" wording to `city-alert-web/src/i18n/messages/lt.ts` (near existing `card_start`, `label_start`) and `city-alert-web/src/i18n/messages/en.ts` (near `card_start`, `label_start`), e.g. `card_recommended_start` / `label_recommended_start` {001-IMPL-04, NFR-001}
- [x] T006 [UI] Add a small shared helper/constant identifying the 11 fixed-ring mission codes (`FIXED_TASK_RING_MISSION_CODES` set + `isFixedTaskRingMission()` in `city-alert-web/src/config/missionsContent.ts`) so components can branch on "is this a fixed-ring mission" without duplicating the code list in each file

## Phase 3: Mission Cards & Detail Page

**Goal**: Cards and the mission detail sidebar/map stop showing a mandatory Finish, and relabel Start as a recommendation, for the 11 fixed-ring missions only.
**Independently testable**: Visiting `/misijos`, `/en/missions`, and any fixed-ring mission's detail page shows the new copy; a non-fixed-ring mission (e.g. `london`) is visually unchanged.

- [x] T007 [UI] In `city-alert-web/src/components/MissionCard.tsx`: for fixed-ring missions (via T006 helper), render `mission.details` (fallback to `mission.description` if `details` is empty per {001-IMPL-08}) instead of the "Pabaiga:"/"Finish:" row, and remove that row entirely for these missions {001-IMPL-03}
- [x] T008 [UI] In `city-alert-web/src/components/MissionCard.tsx`, relabel the Start row for fixed-ring missions using the new i18n key from T005 (`card_recommended_start`) instead of `card_start`; also relabeled the bundle-parts Start row (used only by fixed-ring bundles) and dropped its now-unused Finish rendering, since no bundle content ever set a `finish` value {001-IMPL-04}
- [x] T009 [UI] **Scope correction**: the 11 fixed-ring missions do NOT render via `MissionDetail.tsx`/`/misijos/[slug]` (that route only serves `missionsContent.ts` codes: tuskulenai, ona, kaunas, future, london, etc. — none of which are fixed-ring). They render via 6 dedicated Landing components instead (`KaunoBurtininkasLanding.tsx`, `TrakuBurtininkasLanding.tsx`, `BurtininkoLagaminasLanding.tsx`, `ZverynoBurtininkasLanding.tsx`, `KaunasWizardEnLanding.tsx`, `WizardSuitcaseLanding.tsx`). `MissionDetail.tsx` is untouched (correctly out of scope — it only serves non-fixed-ring missions, FR-011). Real equivalent of the sidebar/legend work done in T011 below. {001-IMPL-03, 001-IMPL-08}
- [x] T010 [UI] Superseded by T011 (relabeling done together with the legend edit per landing component).
- [x] T011 [UI] In all 6 Landing components, removed the "Pabaiga"/"Finish" legend `<li>` (red flag/dot icon) referencing `mission.finish` (or hardcoded finish text in `WizardSuitcaseLanding.tsx`), relabeled the "Pradžia"/"Start" legend text to indicate a recommendation (e.g. "Kauno burtininko rekomenduojama pradžia", "The Kaunas Wizard — recommended start"), and removed `showCenterMarker` where it represented a finish dot (`ZverynoBurtininkasLanding.tsx`). Added a new `highlightFinish?: boolean` prop (default `true`, preserving existing behavior elsewhere) to `MissionMap.tsx`/`MissionMapClient.tsx`; passed `highlightFinish={false}` from all 6 landing components so the last task on the map is no longer colored red as a mandatory finish, while the first task stays amber (recommended start) via existing `highlightEnds`. {001-IMPL-05, 001-IMPL-06}
- [x] T012 [TEST] [P] Added `city-alert-web/src/components/MissionCard.test.tsx` (colocated, matching this repo's convention) covering: fixed-ring mission card shows `details` + relabeled recommended-start with no Finish row, description fallback when `details` is empty, and non-fixed-ring mission card unchanged (still shows Start/Finish) {001-IMPL-03, 001-IMPL-04, 001-IMPL-07}. Written but not executed, per project convention (test execution is `/n-202-test`'s job).
- [x] T013 [TEST] [P] Added `KaunoBurtininkasLanding.test.tsx` and `ZverynoBurtininkasLanding.test.tsx` (representative samples: one with `extraCircles`/kuprinė bundling, one with the `showCenterMarker` removal) covering: no "Pabaiga"/"Finish" legend text, relabeled "rekomenduojama pradžia"/"recommended start" legend text, and `MissionMapClient` receiving `highlightFinish={false}` (mocked to capture props). `TrakuBurtininkasLanding.tsx`, `BurtininkoLagaminasLanding.tsx`, `KaunasWizardEnLanding.tsx`, `WizardSuitcaseLanding.tsx` were edited identically but not each given a dedicated test file, to avoid near-duplicate test files for structurally identical changes — flagged here for reviewer awareness. `MissionDetail.tsx` intentionally not touched/tested (out of scope, confirmed via code search that no fixed-ring mission code is in `missionsContent.ts`). {001-IMPL-05, 001-IMPL-06, 001-IMPL-07}. Written but not executed.

## Phase 4: Mission-Specific FAQ

**Goal**: Each of the 11 fixed-ring missions shows a "where can I start?" FAQ answer naming its own actual locations, while the other shared FAQ questions (phones, team size, shrinking zone, kids) stay shared.
**Independently testable**: Opening any of the 4 Wizard/Backpack landing pages (Bernardinų, Kauno, Trakų, Žvėryno) shows a start-location question specific to that mission's own content.

- [x] T014 [UI] In `city-alert-web/src/config/missionFaq.ts`, added `buildStartQuestion(locale, locations, recommendedStart)` returning a `MissionFaqItem` for "Where can I start the game?" / "Nuo kur galima pradėti žaidimą?" using mission-specific text; `phones`, `teamSize`, `narrowingCircle`, `kids` (and EN equivalents) untouched {001-IMPL-09, 001-IMPL-10}
- [x] T015 [UI] [P] In `city-alert-web/src/config/kaunoBurtininkasContent.ts`: added `kaunoBurtininkasFaq = [buildStartQuestion(...), ...burtininkasFaq]` using the mission's own route + start; updated `KaunoBurtininkasLanding.tsx` to consume it {001-IMPL-09}
- [x] T016 [UI] [P] In `city-alert-web/src/config/trakuBurtininkasContent.ts`: added `trakuBurtininkasFaq`; updated `TrakuBurtininkasLanding.tsx` to consume it {001-IMPL-09}
- [x] T017 [UI] [P] In `city-alert-web/src/config/burtininkoLagaminasContent.ts`: added `burtininkoLagaminasFaq`; updated `BurtininkoLagaminasLanding.tsx` to consume it {001-IMPL-09}
- [x] T018 [UI] [P] In `city-alert-web/src/config/zverynoBurtininkasContent.ts`: added `zverynoBurtininkasFaq` (this mission had no FAQ section before — added one); updated `ZverynoBurtininkasLanding.tsx` to import `MissionFaq` and render it {001-IMPL-09}
- [x] T019 [UI] [P] EN equivalents: added `kaunasWizardEnFaq` in `kaunasWizardEnContent.ts` (renamed the old passthrough re-export to `kaunasWizardEnSharedFaq` to avoid a name clash — `KaunasWizardEnLanding.tsx` needed no import change) and `wizardSuitcaseFaq` in `wizardSuitcaseContent.ts`; updated `WizardSuitcaseLanding.tsx` to consume the latter {001-IMPL-09, NFR-001}
- [x] T020 [TEST] [P] Added `city-alert-web/src/config/missionFaq.test.ts` (data-level, cheaper than rendering all 6 landing pages) verifying `buildStartQuestion()` output, that each of the 6 mission-specific FAQ arrays leads with a distinct/mission-specific start question, and that the remaining shared questions (phones, team size, shrinking zone, kids) are byte-for-byte preserved from `burtininkasFaq`/`geoMissionFaq` — plus the rendering-level checks in `KaunoBurtininkasLanding.test.tsx`/`ZverynoBurtininkasLanding.test.tsx` from T013 {001-IMPL-09, 001-IMPL-10}. Written but not executed.

## Phase 5: Guide Walkthrough Copy

**Goal**: The bilingual game guide no longer claims a mandatory finish point at the circle's centre.
**Independently testable**: `/vadovas` (LT) and `/en/guide` (EN) "Pradedame misiją"/"Starting the mission" slide reads correctly for the new rule.

- [x] T021 [UI] [P] In `city-alert-web/src/config/guideData.ts`, reworded the LT "Misijos pradžia" slide (not "Pradedame misiją" — corrected title from spec draft): removed "Žaidimas baigiasi užduoties rato centre- Pabaiga užduoties aprašyme," merged the "any order" concept into the recommended-start bullet {001-IMPL-11}
- [x] T022 [UI] [P] In `city-alert-web/src/config/guideData.ts`, reworded the EN "Starting the mission" slide: removed "The game finishes at the centre of the task circle — see the Finish point in the mission description." with the equivalent English wording {001-IMPL-11, NFR-001}

## Phase 5b: Follow-up surfaces found in user review (post-implementation)

Found by the user reviewing the rendered pages — surfaces my original task breakdown missed entirely.

- [x] T026 [UI] **CTA cards** (`BurtininkasCtaCards.tsx`, `ZverynoBurtininkasCtaCards.tsx`) had their own `missionStart:`/`missionFinish:` labels, separate from `MissionCard`/landing legends — this is why "Mission start:" was still visible on the Bernardinai page. Relabeled to "Rekomenduojama pradžia:" / "Recommended start:", removed the `missionFinish` rendering block, its prop/type declarations, the now-unneeded `WithOptionalFinish<T>` helper, and the `missionFinish` values from all 4 fixed-ring CTA configs (`kaunoBurtininkasContent.ts`, `trakuBurtininkasContent.ts`, `zverynoBurtininkasContent.ts`, `kaunasWizardEnContent.ts`) {001-IMPL-03, 001-IMPL-04}
- [x] T027 [UI] **Shrinking-zone FAQ answer** (`missionFaq.ts`, LT + EN) said "decide which tasks to do, and in what order" — implying order matters. Reworded to state tasks can be done in any order, with the zone shrinking only affecting *which tasks first* {001-IMPL-09}
- [x] T028 [UI] **Mission-specific FAQ now names the mission explicitly.** `buildStartQuestion()` gained a `missionName` parameter; answers read «Misijos „Bernardinų burtininkas“ užduočių vietos yra fiksuotos … Misijoje „Bernardinų burtininkas“ rekomenduojame pradėti nuo Mindaugo paminklo» so the recommended start can't be confused with the free intro backpack mission's start. All 6 call sites updated; `missionFaq.test.ts` updated for the new signature plus a case asserting the mission name is present {001-IMPL-09}
- [x] T029 [UI] **Intro narrative sentences** in 5 content files described a sequential route ("prasideda prie X … ir baigiasi prie Y" / "begins at X … ends at Y"). Reworded to "apima …" / "covers …" plus an explicit any-order/any-start statement {001-IMPL-11}
- [x] T030 [UI] Decision: the numbered "Maršrutas"/"Route" `<ol>` section on landing pages is **left unchanged** per user direction (acts as a suggested flow; SEO value in the "maršrutas" keyword; order-freedom is stated elsewhere).
- [x] T031 [UI] **Shrinking play zone removed entirely from these 11 missions.** Data check confirmed why: fixed-ring missions have `circle: false` and `initialDiameter ≈ finalDiameter` (e.g. 1950→1945, a 5 m difference), whereas the genuinely shrinking ones have `circle: true` and shrink hard (`ona` 2000→150, `kaunas` 2500→200). So the whole concept was inapplicable, not just badly worded. Removed/reworded across 4 surfaces:
  - `missionFaq.ts`: dropped `narrowingCircle` from `burtininkasFaq` and `narrowingCircleEn` from `wizardSuitcaseFaqEn` (both arrays serve only fixed-ring missions); deleted the now-unused `narrowingCircleEn` constant. `geoMissionFaq` keeps the question — it's used only by `ona`/`kaunas`.
  - Highlight bullets: deleted the "Kaip „Battle Royale“ žaidimuose… ratas nuolat siaurėja" / "Like in Battle Royale games… keeps shrinking" bullet from all 6 content files (the adjacent "Galimybė užduotis atlikti pasirinkta tvarka" bullet already covers order-freedom).
  - SEO descriptions + map image alt texts: removed "ir siaurėjantis ratas" / "and a shrinking play zone" in all 6 content files.
  - Map legends: relabeled "… siaurėjantis ratas" → "… žaidimo ratas" and "… shrinking play zone" → "… play zone" in all 6 landing components.
  - `missionFaq.test.ts`: added `it.each` asserting the shrinking-zone question is **absent** from all 6 fixed-ring FAQ arrays and still **present** in `geoMissionFaq`, so this can't regress.

## Phase 6: Polish & Regression

- [ ] T023 [TEST] Run the full `city-alert-web` Vitest suite (`npm test`) and confirm all existing tests still pass, with pristine output (no unexpected warnings/errors) per project testing standards
- [ ] T024 [UI] Manually spot-check (or automate via existing test infra) that a non-fixed-ring mission (e.g. `london`, `soviets2`) still shows the original Start/Finish behavior on its card, detail page, and map legend — no regression {001-IMPL-07}
- [ ] T025 [UI] Verify LT/EN parity across all changed surfaces: mission cards, mission detail sidebar/map legend, FAQ, guide — every new string has both an LT and EN version {NFR-001}

---

## Dependencies

### Task Dependencies
- T001 → informs scope of T002 (which missions still need `details` authored)
- T002 → T003 → T004 (data must exist before script change is meaningful; script change must land before regenerating)
- T004 → T007, T009, T011 (UI needs real generated `details` data to render/verify against, though UI code itself can be written in parallel using fallback per {001-IMPL-08})
- T005 → T008, T010, T011 (relabeling needs the new i18n key to exist first)
- T006 → T007, T008, T009, T010, T011 (all conditional fixed-ring branching depends on the shared mission-code helper)
- T007, T009 → T012, T013 (tests need implementation in place, or can be written first if TDD is desired — not required here since tests were not explicitly requested but included for constitution compliance)
- T014 → T015, T016, T017, T018, T019 (per-mission FAQ composition needs the shared builder function first)
- T015–T020 independent of T021–T022 (FAQ stream vs. guide-copy stream)
- All implementation (T002–T022) → Polish (T023–T025)

### Work Stream Dependencies
*From plan.md Work Streams section*
- [UI] tasks depend on [DB] tasks (T002–T004) for real data, but can be developed against fallback (`description`) text in the interim per FR-012
- [TEST] tasks depend on [UI] and [DB] implementations completing first

---

## Parallel Execution Examples

### Cross-file [P] batch — per-mission FAQ content (after T014)
```
Task: "[UI] [P] T015 Update kaunoBurtininkasContent.ts FAQ"
Task: "[UI] [P] T016 Update trakuBurtininkasContent.ts FAQ"
Task: "[UI] [P] T017 Update burtininkoLagaminasContent.ts FAQ"
Task: "[UI] [P] T018 Update zverynoBurtininkasContent.ts FAQ"
Task: "[UI] [P] T019 Update kaunasWizardEnContent.ts (and other _en files) FAQ"
```

### Cross-file [P] batch — guide copy
```
Task: "[UI] [P] T021 Reword LT guide slide in guideData.ts"
Task: "[UI] [P] T022 Reword EN guide slide in guideData.ts"
```
Note: T021 and T022 touch the same file (`guideData.ts`) in different, non-overlapping sections (LT array vs. EN array) — treat as parallel-safe but coordinate to avoid merge conflicts if run by different executors.

---

## Notes
- [P] tasks touch different files (or clearly separated sections of the same file) with no dependency on incomplete same-stream work.
- Per project constitution: write test files but do not execute them during implementation — test execution happens via `/n-202-test` (T023 here is a repo-standard full-suite regression run and may be deferred to that command instead of run during `/n-201-implement`).
- Commit after each task, per repository git workflow standards (commits are the user's responsibility per prior session guidance — do not run `git commit`/`git push`).
- Avoid: vague tasks, same-file conflicts, wrong stream assignment.

## Task Completeness Checklist
- [x] All acceptance criteria from plan.md (001-IMPL-01 through 001-IMPL-12, NFR-001) have corresponding tasks
- [x] Each task specifies exact file path
- [x] No [P] task modifies the same file as another [P] task in a conflicting way
- [x] Each task has a correct work stream tag ([UI], [DB], [TEST])
- [x] Stream dependencies match plan.md Work Streams section
