# Implementation Plan: Fixed Task Ring — Remove Start/Finish Positioning

**Branch**: `001-fixed-task-ring` | **Date**: 2026-09-17 | **Spec**: [spec.md](./spec.md)
**Input**: Feature specification `specs/001-fixed-task-ring/spec.md`

## Summary

Eleven Wizard Suitcase / Fairy Backpack missions moved to a **fixed task ring**: players may complete tasks in any order, starting from anywhere in the ring. `city-alert-web` still presents these missions with a rigid "Start"/"Finish" pair (cards, mission detail sidebar, map legend/markers, FAQ, guide walkthrough), which is now misleading. This plan updates the data pipeline (`missions.json` → `generate_public_missions.py` → generated public JSON) and the web presentation layer (mission cards, mission detail sidebar, map legend, per-mission FAQ, and the bilingual guide) so these 11 missions communicate "start anywhere, any order, recommended starting point X," while all other missions keep the current Start/Finish behavior unchanged.

This is a frontend content/presentation change on top of an existing content pipeline — no new backend service, database schema, or API endpoint is introduced.

## Implementation Conflicts

**Status**: No Conflicts Found

No prior `specs/001-*`/plan.md exists in this repository (this is the first tracked feature). No conflicting implementations to reconcile.

**Conflict Check Date**: 2026-09-17
**Checked Against**: (none — first feature in repo)

---

## Technical Context

**Language/Version**: TypeScript ~5, Python 3 (content generation script only)
**Primary Dependencies**: Next.js 16 (App Router), React, existing `city-alert-web` i18n message system (`src/i18n/messages/{lt,en}.ts`)
**Storage**: JSON content files — `city-alert-data/v1/missions.json` (source of truth), generated `city-alert-web/public/missions/{public_missions_{lang}.json, {code}.json}` (build artifact consumed by web)
**Testing**: Vitest (existing `city-alert-web` unit/integration suite); no new test framework introduced
**Target Platform**: Web (desktop + mobile browsers), static-export Next.js site
**Project Type**: Single web frontend + a standalone content-generation script (`city-alert-tools/missiontools/generate_public_missions.py`)
**Performance Goals**: N/A — content/copy change only, no new rendering cost
**Constraints**: Must not change behavior for the 13 non-fixed-ring missions (regression risk); must keep LT/EN parity per existing i18n conventions
**Scale/Scope**: 11 missions affected (`kaunas_kuprine`, `kaunas_fairy_en`, `kauno_burtininkas`, `kaunas_wizard_en`, `vilnius_kuprine`, `vilnius_fairy_en`, `bernardinu_burtininkas`, `bernardinai_wizard_en`, `trakai_kuprine`, `traku_burtininkas`, `zveryno_burtininkas`); ~7 source files touched in `city-alert-web`, 1 script in `city-alert-tools`, 1 data file in `city-alert-data`

## Constitution Check

**Applicable Constitution**: frontend
**Source Documents**:
- `../.ai_project_memory/constitution.md`
- `../.ai_project_memory/constitution-frontend.md`

### Compliance Checklist

- [x] **1.2**: Naming conventions — no new components introduced; existing camelCase config files (`missionFaq.ts`, `guideData.ts`) and PascalCase components (`MissionCard.tsx`, `MissionDetail.tsx`) keep current conventions.
- [x] **1.3**: No silent failures — fallback to `description` when `details` is missing (FR-012) is explicit, not a swallowed error.
- [x] **VI. Path Aliases**: All edits use existing `@/*` aliasing; no new alias needed.
- [x] **IX. Anti-Patterns**: Avoid hardcoding user-visible strings outside the i18n system for shared labels (`card_start`, `card_finish`, new "recommended start" label) — these go into `src/i18n/messages/{lt,en}.ts` per existing pattern. Mission-specific FAQ/detail copy (per-mission locations) is content data, not shared UI chrome, and follows the existing precedent of per-mission content files (`kaunoBurtininkasContent.ts` etc.) rather than the i18n message files.
- [x] **VIII. Testing (Vitest)**: New/changed rendering logic (conditional Finish-field suppression, mission-specific FAQ item) gets unit/integration test coverage in `__tests__/` per constitution §8, using existing Vitest setup — no new framework.

**Violations Found**: None
**Remediation**: N/A

## Project Structure

### Documentation (this feature)
```
city-mission-hub/specs/001-fixed-task-ring/
├── spec.md              # Feature specification (input)
├── plan.md              # This file
└── checklists/
    └── requirements.md  # Spec quality checklist (already passed)
```
*(No research.md / data-model.md / contracts/ generated — this feature has no unresolved technical unknowns and no new API surface; see "Phase 0/1 scope reduction" note below.)*

### Source Code (repository root: `/Users/dslavec1/citiy-alert-project`)
```
city-alert-data/
└── v1/missions.json                       # Add/update `details` for the 11 fixed-ring missions

city-alert-tools/missiontools/
└── generate_public_missions.py            # Pass `details` through to generated public JSON (line ~155, alongside existing start/finish passthrough)

city-alert-web/
├── src/components/
│   ├── MissionCard.tsx                    # Card: swap Finish row for `details`; relabel Start as "recommended"
│   ├── MissionDetail.tsx                  # Sidebar: same swap; map legend — drop Finish marker/legend entry, relabel Start marker
│   └── MissionFaq.tsx                     # (read-only reference — renders whatever FAQ items it's given; likely no change needed)
├── src/config/
│   ├── missionFaq.ts                      # Add mechanism for mission-specific "where to start" FAQ item, keep shared items (phones, team size, shrinking zone, kids) as-is
│   ├── missionsContent.ts                 # If any of the 11 missions are represented here, apply the same FAQ change
│   ├── kaunoBurtininkasContent.ts         # Landing page content: start/finish block (lines ~74-92) → details-based copy; FAQ import → mission-specific FAQ
│   ├── trakuBurtininkasContent.ts         # Same pattern for Trakų burtininkas / Trakai kuprinė
│   ├── burtininkoLagaminasContent.ts      # Same pattern for Bernardinų burtininkas / Vilnius kuprinė
│   ├── zverynoBurtininkasContent.ts       # Same pattern for Žvėryno burtininkas
│   ├── kaunasWizardEnContent.ts           # EN counterpart(s) — same pattern
│   └── guideData.ts                       # LT "Pradedame misiją" + EN "Starting the mission" slides — reword per FR-009
└── src/i18n/messages/
    ├── lt.ts                              # card_start/card_finish/label_start/label_finish — add "recommended start" label variant
    └── en.ts                              # same, English
```

**Structure Decision**: Existing single-app Next.js structure (`city-alert-web`) plus its existing companion content-generation script (`city-alert-tools`) and content data repo (`city-alert-data`). No new services, packages, or directories are created — every change lands in an existing file identified above.

## Phase 0/1 scope reduction (rationale)

This feature has **no NEEDS CLARIFICATION items** (all resolved in spec.md Clarifications), **no new entities beyond the existing `Mission` and `MissionFaqItem` shapes already documented in spec.md §8**, and **no API contracts** (it is a static-content/JSON-generation change, not a service). Per user direction, Phase 0 (`research.md`) and Phase 1 (`data-model.md`, `contracts/`) are therefore skipped as not applicable — the "Key Entities" section of spec.md already serves the purpose data-model.md would, and no OpenAPI/GraphQL contract exists to generate. Proceeding directly to Phase 2 task planning.

## Phase 2: Task Planning Approach

**Task Generation Strategy** (executed by `/n-107-tasks`, described here only):
- Data/pipeline tasks first (missions.json → generate_public_missions.py → regenerated public JSON) since everything downstream depends on `details` being present in the generated JSON consumed by web.
- Shared building blocks next: i18n labels (`lt.ts`/`en.ts`), `missionFaq.ts` mechanism for mission-specific FAQ item.
- Per-surface UI tasks: `MissionCard.tsx`, `MissionDetail.tsx` (sidebar + map legend).
- Per-mission content tasks [P]: the 4 landing-page content files, each independent of the others (parallelizable).
- Guide copy tasks [P]: `guideData.ts` LT + EN slide updates.
- Test tasks: unit/integration coverage for card/sidebar conditional rendering and mission-specific FAQ content, plus a regression check confirming non-fixed-ring missions are unchanged.

**Ordering Strategy**: Data pipeline → shared labels/FAQ mechanism → shared components (Card, Detail) → per-mission content files (parallel) → guide copy (parallel) → tests.

**Estimated Output**: ~15-20 tasks in tasks.md (small/medium content-and-presentation feature).

## Dependencies Analysis

### Prerequisites
| Dependency | Source | Status | Notes |
|------------|--------|--------|-------|
| `details` field present in `missions.json` | `city-alert-data` | Required | Must be authored for all 11 fixed-ring missions before web changes can render real data |
| `generate_public_missions.py` passthrough | `city-alert-tools` | Required | Without this, `details` never reaches `city-alert-web`'s generated JSON regardless of missions.json content |

### Provides (to other features)
| Output | Used By | Description |
|--------|---------|--------------|
| Mission-specific FAQ mechanism in `missionFaq.ts` | Future mission content updates | Any future mission needing a non-shared FAQ answer can reuse the same override pattern |

---

## Work Streams

### Active Streams for This Feature
- [x] [UI] - Frontend components (`MissionCard.tsx`, `MissionDetail.tsx`), per-mission content configs, i18n labels, guide copy
- [ ] [API] - N/A (no backend/API change)
- [x] [DB] - Content data change only (`missions.json` is flat-file content, not a database, but functionally equivalent "data" work — tagged here for tracking)
- [x] [TEST] - Vitest unit/integration coverage for conditional rendering + FAQ content
- [ ] [INFRA] - N/A
- [ ] [INT] - N/A (single app, no cross-service integration)

### Stream Dependencies
- [UI] depends on: [DB] (content data) — the `details` field and per-mission FAQ copy must exist before UI can render real values (UI can be built against fallback/description text in the interim per FR-012).
- [TEST] depends on: [UI] and [DB] implementations.

---

## Complexity Tracking

*No Constitution Check violations — table intentionally empty.*

---

## Acceptance Criteria

*Copied from spec.md Functional Requirements and Test Cases; tagged per this plan since no BRD exists for this feature.*

### Data & Pipeline
- [001-IMPL-01] `missions.json` has a non-empty `details` field for all 11 fixed-ring missions {derived from FR-001}
- [001-IMPL-02] `generate_public_missions.py` includes `details` in its output dict for `public_missions_{lang}.json` and per-mission `{code}.json` {derived from FR-010}

### Mission Cards & Detail Page
- [001-IMPL-03] Fixed-ring mission cards show `details` text instead of a "Finish"/"Pabaiga" row {FR-002, FR-003; TC-1}
- [001-IMPL-04] Fixed-ring mission cards/sidebar show `start` labeled as a recommendation, not a mandatory field {FR-004; TC-2, TC-3}
- [001-IMPL-05] Fixed-ring mission detail map legend has no "Misijos pabaiga"/"Mission finish" entry or marker {FR-005; TC-4}
- [001-IMPL-06] Fixed-ring mission detail map's start marker/legend (if shown) is labeled as recommended {FR-006; TC-4}
- [001-IMPL-07] Non-fixed-ring missions render identically to current behavior (regression) {FR-011; TC-5}
- [001-IMPL-08] A fixed-ring mission missing `details` falls back to `description`, still suppresses "Finish" {FR-012}

### FAQ & Guide
- [001-IMPL-09] Each fixed-ring mission's FAQ includes a "where to start" question with mission-specific location/recommendation text {FR-007, FR-008; TC-6}
- [001-IMPL-10] Shared FAQ items (phones, team size, shrinking zone, kids) remain shared/unchanged for these missions {FR-008}
- [001-IMPL-11] `guideData.ts` LT "Pradedame misiją" and EN "Starting the mission" slides no longer claim the game finishes at the circle's centre or reference a "Finish point" {FR-009; TC-7}

### Localization
- [001-IMPL-12] All new/changed copy exists in both `lt.ts` and `en.ts` (or their per-mission LT/EN content-file equivalents) {NFR-001}

---
*Based on Constitution - See `../.ai_project_memory/constitution.md`, `../.ai_project_memory/constitution-frontend.md`*
