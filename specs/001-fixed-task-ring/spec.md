# Fixed Task Ring — Remove Start/Finish Positioning Specification

**Feature Branch**: `001-fixed-task-ring`
**Created**: 2026-09-17
**Status**: Done — built in city-alert-web (`isFixedTaskRingMission`, `MissionCard.tsx`, tests), committed `6035f57` on `main` 2026-09-17, deployed. (status updated 2026-12-03)
**Priority**: Medium
**Input**: User description: "ziure esme tokia kad visose burtininko lagamino ir kuprines misijose as pakeiciau conept, dabar uzduociu ratas yra fixed. reikia perziureti city_alert_web, ir esme kad nereikia start'o ir finisnh'o pozicionuoti. visur reikia padaryti mazdaug taip 'details': 'Cathedral square, Bernardinai Garden, St. Anne's Church. Start anywhere and complete the tasks in any order.', ir tas turi buti web'e, bei web'o kortelese, faq ir duk reikia pakeisti klausima. Nuo kur galime pradeti zaidima. kad pradeti galima nuo bet ir bet kurios uzduoties, taciau rekomenduojama nuo ten ir ten (pirma uzuodtis)"

---

## 1. Primary User Story

As a **prospective player browsing city-alert-web** (mission cards, mission detail page, or the game guide), I want to understand that a Wizard Suitcase / Fairy Backpack mission's tasks live in a **fixed ring of locations** that I can tackle **in any order, starting from anywhere I like**, so that I don't mistakenly think I must find one specific "start" point or reach one specific "finish" point before I can play.

## 2. Details

**Problem:** The Wizard Suitcase (Burtininko lagaminas) and Fairy Backpack (Kuprinė) mission format changed: the task ring is now **fixed** (a defined set of locations), and tasks can be completed in any order starting from any point in the ring. However, city-alert-web still communicates the **old concept** everywhere:
- Mission cards and the mission detail sidebar show a rigid "Pradžia:" (Start) / "Pabaiga:" (Finish) pair, implying a mandatory start point and a mandatory end point.
- The mission detail map shows a "Misijos pradžia" (amber pin) and "Misijos pabaiga" (red pin) legend/markers tied to specific coordinates.
- The Guide (`/vadovas`, `/en/guide`) walkthrough slide "Pradedame misiją" / "Starting the mission" states the game "finishes at the centre of the task circle" and points to a "Finish point in the mission description" — both no longer true for fixed-ring missions.
- The FAQ ("DUK") shown on Wizard/Backpack landing pages does not currently answer "where can I start the game?" at all, and the shared FAQ content block is reused verbatim across multiple missions/cities, so it cannot currently hold a mission-specific answer.

This creates a mismatch between what the fixed-ring missions actually require and what players are told before and during the game, which can cause confusion or a perceived need to travel to one exact spot before starting.

**Requirement Conflicts:** Requirement conflict check completed — no conflicts found (no prior UC-XX/EN-XX specifications exist in this repository as of 2026-09-17; this is the first tracked feature).

## 3. Workflow

**Business Workflow:**
- Step 1: A content editor updates a mission's data (`city-alert-data/v1/missions.json`) for a Wizard Suitcase / Fairy Backpack mission, adding/updating a `details` field that lists the fixed task locations and states tasks can be done in any order, and updates the `start` field to hold the **recommended** (not mandatory) starting location.
- Step 2: The editor regenerates the public mission data (`city-alert-tools/missiontools/generate_public_missions.py`) so `city-alert-web` receives the updated `details` and `start` values.
- Step 3: A visitor opens `/misijos` (or `/en/missions`) and sees a mission card for a fixed-ring mission. Instead of rigid "Start:"/"Finish:" fields, the card shows the mission's `details` text describing the fixed locations and the "start anywhere, any order" note.
- Step 4: The visitor opens the mission detail page. The sidebar shows the same fixed-ring framing (details text + a "recommended starting point" instead of a mandatory "Start"), and the "Finish" field/marker is no longer shown for these missions. The map no longer shows a finish marker; the start marker (if shown) is labeled as a recommendation.
- Step 5: The visitor reads the mission's FAQ block and finds a question ("Where can I start the game?") whose answer names that specific mission's fixed locations and recommended starting point (not a generic, city-agnostic answer).
- Step 6: The visitor (or a Lithuanian-speaking visitor) opens the Guide (`/vadovas` or `/en/guide`) and reads a "Starting the mission" step that reflects the new rule: tasks can be started in any order from anywhere inside the play zone; a recommended starting point may be suggested per mission; there is no separate "finish point" for fixed-ring missions.

**Test Cases / Acceptance Scenarios:**
- **TC-1:** Mission card for a fixed-ring mission — Given a mission (e.g. `bernardinu_burtininkas`) has a non-empty `details` field, when its card renders on `/misijos` or `/en/missions`, then the card shows the `details` text instead of the old "Pabaiga:"/"Finish:" line, and does not render a "Finish"/"Pabaiga" row.
- **TC-2:** Mission card still shows a recommended start — Given the same mission has a `start` value, when the card renders, then it shows the start value labeled as a recommendation (e.g. "Rekomenduojama pradžia:" / "Recommended start:"), not as "Pradžia:"/"Start:" implying a mandatory point.
- **TC-3:** Mission detail sidebar — Given a fixed-ring mission's detail page, when the sidebar "Details" card renders, then it shows the `details` description, the recommended start, and does **not** show a "Finish"/"Pabaiga" field.
- **TC-4:** Map legend/markers — Given a fixed-ring mission's map is shown, when the legend renders, then the red "Misijos pabaiga"/"Mission finish" marker and its legend entry are removed; the amber start marker (if kept) is relabeled to indicate it is a recommendation, not a requirement.
- **TC-5:** Non-fixed-ring missions unaffected — Given a mission that is not a Wizard Suitcase / Fairy Backpack mission (e.g. `london`, `soviets2`, `worlde`), when its card/detail page renders, then the existing Start/Finish behavior is unchanged.
- **TC-6:** Mission-specific FAQ answer — Given a fixed-ring mission's landing/detail page FAQ section, when the visitor views it, then a question equivalent to "Where can I start the game?" appears with an answer naming that mission's actual fixed locations and recommended starting point (e.g. "You can start anywhere among Cathedral Square, Bernardinai Garden, and St. Anne's Church — we recommend starting at St. Anne's Church — and complete tasks in any order.").
- **TC-7:** Guide walkthrough updated — Given a visitor opens `/vadovas` (LT) or `/en/guide` (EN), when they reach the "Pradedame misiją"/"Starting the mission" step, then the bullets no longer state the game "finishes at the centre of the task circle" or reference a "Finish point in the mission description"; instead they state tasks can be completed in any order from anywhere inside the play zone, with a per-mission recommended starting point shown in the mission description.
- **TC-8:** Data pipeline passthrough — Given `missions.json` has a `details` field set for a mission, when `generate_public_missions.py` runs, then the generated `public_missions_{lang}.json` and per-mission JSON files include the `details` value so `city-alert-web` can render it.

**Edge Cases:**
- What happens when a fixed-ring mission has no `details` field yet (not migrated)? The card/detail page falls back to the existing `description` field and existing `start` value (labeled as recommended); no "Finish" field is shown for missions flagged as fixed-ring. *(Answer from Q&A: fixed-ring missions are the explicit named subset below; unmigrated missions in that subset should not silently show broken/empty UI.)*
- What happens for missions that are not in the fixed-ring subset? They keep the current Start/Finish behavior unchanged (see TC-5). *(Answer from Q&A.)*
- What happens to the map's finish marker/pin data (coordinates) already stored for fixed-ring missions? The `finish` field's coordinate data may remain in the underlying data (e.g. for the mobile app), but city-alert-web must stop rendering it as meaningful for fixed-ring missions. *(Answer from Q&A.)*
- How does the FAQ answer differ per mission when the current FAQ content (`burtininkasFaq`, `geoMissionFaq`) is a single shared, non-mission-specific list reused across `BurtininkoLagaminasLanding`, `TrakuBurtininkasLanding`, and `KaunoBurtininkasLanding`? The "where to start" question must become mission-specific content (sourced from each mission's data/details), not part of the shared static FAQ list. *(Answer from Q&A.)*

---

## 4. Requirements

**Requirement Documents:**
- No BRD/Jira/Confluence/Figma source exists for this feature; requirements are derived directly from stakeholder dialogue (this spec's Clarifications) and current codebase inspection.

**Functional Requirements:**
- **FR-001**: For the fixed-ring mission subset (`kaunas_kuprine`, `kaunas_fairy_en`, `kauno_burtininkas`, `kaunas_wizard_en`, `vilnius_kuprine`, `vilnius_fairy_en`, `bernardinu_burtininkas`, `bernardinai_wizard_en`, `trakai_kuprine`, `traku_burtininkas`, `zveryno_burtininkas`), the mission data MUST carry a `details` field describing the fixed task locations and stating that tasks can be completed in any order. {Source: AI, ID: N/A}
- **FR-002**: `city-alert-web` mission cards (`MissionCard.tsx`) MUST display the mission's `details` text for fixed-ring missions instead of the current "Pabaiga:"/"Finish:" line. {Source: AI, ID: N/A}
- **FR-003**: `city-alert-web` mission cards and the mission detail sidebar (`MissionDetail.tsx`) MUST NOT display a "Finish"/"Pabaiga" field for fixed-ring missions. {Source: AI, ID: N/A}
- **FR-004**: `city-alert-web` mission cards and the mission detail sidebar MUST continue to display the mission's `start` value for fixed-ring missions, but relabeled to communicate it is a **recommendation**, not a mandatory starting point (e.g. "Recommended start" / "Rekomenduojama pradžia"). {Source: AI, ID: N/A}
- **FR-005**: The mission detail map legend/markers MUST NOT show a "Misijos pabaiga"/"Mission finish" marker or legend entry for fixed-ring missions. {Source: AI, ID: N/A}
- **FR-006**: The mission detail map's start marker/legend entry, where shown for fixed-ring missions, MUST be labeled/worded to indicate it is a recommended starting point, not a required one. {Source: AI, ID: N/A}
- **FR-007**: Each fixed-ring mission's FAQ content MUST include a question equivalent to "Where can I start the game?" whose answer is specific to that mission — naming its actual fixed task locations and its recommended starting location/task — rather than a generic city-agnostic answer. {Source: AI, ID: N/A}
- **FR-008**: The shared FAQ content mechanism currently used by `BurtininkoLagaminasLanding`, `TrakuBurtininkasLanding`, and `KaunoBurtininkasLanding` (`burtininkasFaq`/`geoMissionFaq` in `missionFaq.ts`) MUST be extended so the "where to start" question can carry mission-specific content while the remaining shared questions (phones, team size, shrinking zone, kids) remain shared as-is. {Source: AI, ID: N/A}
- **FR-009**: The Guide walkthrough step "Pradedame misiją" / "Starting the mission" (`guideData.ts`, both LT and EN) MUST be reworded to remove the claim that "the game finishes at the centre of the task circle" and the reference to a "Finish point in the mission description," and MUST instead state that tasks can be completed in any order from anywhere inside the play zone, with a per-mission recommended starting point noted in the mission description. {Source: AI, ID: N/A}
- **FR-010**: `generate_public_missions.py` MUST pass the `details` field from `missions.json` through to the generated public mission JSON files (`public_missions_{lang}.json` and per-mission `{code}.json`) so `city-alert-web` can consume it. {Source: AI, ID: N/A}
- **FR-011**: Missions outside the fixed-ring subset listed in FR-001 MUST retain their current Start/Finish display behavior in `city-alert-web`, unchanged by this feature. {Source: AI, ID: N/A}
- **FR-012**: For a fixed-ring mission whose `details` field has not yet been populated in `missions.json`, `city-alert-web` MUST fall back to the mission's existing `description` field for card/detail display rather than showing an empty or broken layout, while still suppressing the "Finish" field per FR-003. {Source: AI, ID: N/A}

**Feature-Specific Non-Functional Requirements (NFRs):**
- **NFR-001**: All player-facing copy changes MUST be provided in both Lithuanian and English, matching the existing bilingual structure of `city-alert-web` (`i18n/messages/lt.ts` / `en.ts`, `guideData.ts` LT/EN slide arrays, `missionFaq.ts` LT/EN blocks).

**Out of Scope:**
- **Mobile app (`city-alert`) behavior/UI** — This feature only covers `city-alert-web` presentation; the mobile app's in-game start/finish location-check logic is not modified.
- **Underlying `finish` coordinate data removal** — The `finish` field/coordinates may remain in `missions.json` and generated public JSON for other consumers (e.g. the app); this feature only stops city-alert-web from rendering it as a meaningful "finish point" for fixed-ring missions.
- **Non-fixed-ring missions** (e.g. `london`, `soviets`, `soviets2`, `soviets3`, `future`, `worlde`, `ona`, `ona_en`, `tuskulenai`) — these keep existing Start/Finish web behavior unchanged.

**Clarifications:**
- 2026-09-17 Q: Should `start`/`finish` fields be removed from the data model entirely, or does city-alert-web just stop using them? → A: Web ignores/relabels start and finish; the underlying fields are not necessarily removed from the data model.
- 2026-09-17 Q: What should happen to the map's start/finish markers? → A: Start marker can remain, relabeled as a recommendation; the finish marker/point becomes irrelevant and should be removed from city-alert-web.
- 2026-09-17 Q: Should the "where to start" FAQ answer be one generic answer for all missions, or per-mission specific? → A: Per-mission specific — each mission's FAQ answer must name its own recommended starting location(s), e.g. "recommended to start at the Mindaugas Monument" for one mission and a different location for another.
- 2026-09-17 Q: Should the `details` field / new fixed-ring messaging apply to all 24 missions in `missions.json`, or only a subset? → A: Only the Wizard Suitcase (burtininkas) / Fairy Backpack (kuprinė) missions — the specific named subset in FR-001. Other missions are out of scope.
- 2026-09-17 Q (implicit, confirmed via codebase check): Does city-alert-web read `missions.json` directly? → A: No — it consumes generated files produced by `city-alert-tools/missiontools/generate_public_missions.py`, which must be updated to pass through `details`, and must be re-run after editing `missions.json`.

---

## 5. Deferred Decisions

- **Item:** Exact final copy wording for the reworded FAQ answers, guide slide bullets, and card/sidebar labels (e.g. "Recommended start" vs "Suggested starting point" phrasing) in both languages. — **Rationale:** Precise player-facing wording is a content/UX craft decision best finalized alongside a native-speaker/content reviewer during implementation, using the requirements and examples above as the contract. — **Resolution phase:** Implementation.
- **Item:** Whether to keep the map's amber "recommended start" marker visible by default or make it a secondary/optional map layer. — **Rationale:** This is a visual design choice with UI trade-offs (map clutter vs. helpfulness) not critical to the core behavior change. — **Resolution phase:** Planning.
- **Item:** Whether `missionFaq.ts` should be restructured so each fixed-ring mission gets its own FAQ array (composing shared + mission-specific items), or whether the mission-specific "where to start" question is injected via a separate mechanism (e.g. a function that takes mission data and returns the FAQ item). — **Rationale:** This is an implementation-detail choice about code structure, not a business requirement. — **Resolution phase:** Planning.

---

## 6. Definition of Done

- All functional requirements (FR-001 to FR-012) implemented and verified
- All test cases (TC-1 to TC-8) pass
- Edge cases handled and tested
- Bilingual (LT/EN) copy reviewed and in place for all changed surfaces (mission cards, mission detail sidebar, map legend, FAQ, guide)
- `city-alert-data/v1/missions.json` updated with `details` for the fixed-ring mission subset, and `generate_public_missions.py` re-run to regenerate `city-alert-web/public/missions/*.json`
- Non-fixed-ring missions verified unchanged (regression check)

---

## 8. Key Entities

**Mission (`missions.json` / generated public mission JSON):** A single game mission definition consumed by city-alert-web.
- **Purpose:** Drives mission cards, mission detail page, and map rendering.
- **Key attributes:** `code`, `title`, `description`, `details` *(new/extended usage — fixed task locations + "any order" statement)*, `start` *(now framed as a recommendation, not a requirement, for fixed-ring missions)*, `finish` *(retained in data but no longer rendered as meaningful for fixed-ring missions)*, `city`, `geoMission`, `tasksCount`.
- **Relationships:** Generated from `missions.json` by `generate_public_missions.py` into `public_missions_{lang}.json` and per-mission `{code}.json` files that `city-alert-web` reads.

**Mission FAQ Item (`missionFaq.ts`):** A question/answer pair shown on mission landing/detail pages.
- **Purpose:** Answers common player questions; currently a shared, non-mission-specific list reused across several landing pages.
- **Key attributes:** `question`, `answer`, optional `images`.
- **Relationships:** Needs a mission-specific variant/override for the "where to start" question, sourced from that mission's `details`/`start` data, while other FAQ items remain shared.

---

## 12. References

**Project Context:**
- Constitution: `.ai_project_memory/constitution.md`, `.ai_project_memory/constitution-frontend.md`
- General Overview: `.ai_project_memory/general-overview.md`
- Architecture: `.ai_project_memory/architecture.md`

**Related Code (for traceability, not implementation prescription):**
- `city-alert-web/src/components/MissionCard.tsx`
- `city-alert-web/src/components/MissionDetail.tsx`
- `city-alert-web/src/config/missionFaq.ts`
- `city-alert-web/src/config/guideData.ts`
- `city-alert-web/src/i18n/messages/lt.ts`, `en.ts`
- `city-alert-data/v1/missions.json`
- `city-alert-tools/missiontools/generate_public_missions.py`

---

## Review & Acceptance Checklist

### Content Quality
- [x] No implementation details (languages, frameworks, APIs) — file/component names are cited only for traceability of WHAT must change, not HOW
- [x] Focused on user value and business needs
- [x] Written for non-technical stakeholders
- [x] All mandatory sections completed

### Requirement Completeness
- [x] No [NEEDS CLARIFICATION] markers remain
- [x] Requirements are testable and unambiguous
- [x] Success criteria are measurable
- [x] Scope is clearly bounded
- [x] Dependencies and assumptions identified

### Traceability & Context
- [ ] BRD requirements linked (if BRD exists) — N/A, no BRD exists
- [ ] Jira/Confluence references included (if applicable) — N/A, none provided
- [ ] Figma designs referenced (if applicable) — N/A, none provided
- [x] All clarifications documented with timestamps
- [x] Deferred decisions documented

---

## Execution Status

- [x] User description parsed
- [x] Key concepts extracted
- [x] Ambiguities marked and resolved via Socratic dialogue
- [x] User scenarios defined
- [x] Requirements generated
- [x] Entities identified
- [x] Review checklist passed
