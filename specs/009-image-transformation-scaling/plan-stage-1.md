# Implementation Plan: 009 Stage 1 — Image Model Migration

**Branch**: `009-image-transformation-scaling` | **Date**: 2026-11-09 | **Spec**: `spec.md` §7 Stage 1
**Input**: `spec.md`, `migration-analysis.md`, `research.md` §9 (SDK findings for this stage)
**Decisions**: D1 (`@google/genai`), D2 (`deploy-prod.yml`) and D8 (Node 24, stage 0b) approved 2026-11-09; `npm install` allowed on the development machine.
**Prerequisite**: stage 0b (backend on Node 24) deployed. If it is not, use the fallback version noted under Technical Context.

## Summary

Move image transformation from `@google-cloud/vertexai` + `gemini-2.5-flash-image` (`us-central1`) to `@google/genai`, with model and location set by `TRANSFORM_MODEL` / `TRANSFORM_LOCATION`. The code ships with defaults equal to today's behaviour; prod is then switched to `gemini-3.1-flash-lite-image` on `global` by environment variables. The stored cost is computed from a per-model price table. A Cloud Shell experiment script compares both models (quality, parallel 429s, exact error text) before the switch.

Not in this stage: Cloud Tasks, priorities, removing the semaphore, `geminiValidator.js`, removing `@google-cloud/vertexai` (still used by `geminiValidator.js`).

## Implementation Conflicts

**Status**: No Conflicts Found

Implementation conflict check completed – no conflicts found. No other spec (`001`–`012`, `main`) references `validationProcessor.js`, `transformImage`, `@google-cloud/vertexai` or `deploy-prod.yml`.

**Conflict Check Date**: 2026-11-09
**Checked Against**: all `specs/*/plan*.md`, `specs/*/tasks*.md`, `specs/*/*.md` (grep)

---

## Technical Context

**Language/Version**: Node.js 24 after stage 0b (Docker `node:24-alpine`, CI `node-version: '24'`); TypeScript 5.9 / JavaScript (ESM, NodeNext)
**Primary Dependencies**: `@google/genai` **^3.0.0** (new; needs Node ≥ 22 — research §9.1). Fallback if stage 0b is not deployed: `^2.32.0` — same API for everything used here. Sharp 0.34, `@google-cloud/storage` (unchanged)
**Storage**: PostgreSQL `jobs.result_json` / `usage_json` — shape of `transformationUsage` unchanged; no schema change
**Testing**: Jest 30 (ESM, `jest.unstable_mockModule`), unit tests run offline on the development machine
**Target Platform**: Cloud Run `europe-central2`, Vertex AI `global` (new model) / `us-central1` (default)
**Project Type**: single backend service (`city-alert-backend`)
**Performance Goals**: unchanged; model timeout stays 240 s per attempt
**Constraints**: FC-2 (no calls to backend or GCP from the development machine); defaults must reproduce today's behaviour (NFR-004); `deploy-prod.yml` replaces env vars on every deploy (FC-3)
**Scale/Scope**: ~1 new module, 1 modified service, 1 deleted file, 1 new script, 1 workflow change, tests

## Constitution Check

**Applicable Constitution**: backend + core
**Source Documents**:
- `../../.ai_project_memory/constitution.md`
- `../../.ai_project_memory/constitution-backend.md`
- `../../.ai/0_core_memory/coding-standards.md`

### Compliance Checklist

- [x] **Core 1.1 SRP**: model call, config and pricing move to their own module; `validationProcessor.js` keeps orchestration
- [x] **Core 1.2 Naming**: camelCase service file `imageTransformation.ts`
- [x] **Core 1.3 No silent failures**: unknown model in the price table logs a warning and stores `cost: null` instead of a wrong number
- [x] **Core 2 Security**: no credentials in code; Vertex via Application Default Credentials; experiment script writes player photos only to a git-ignored folder
- [x] **Core 3 Git**: user commits; Conventional Commits; no `--no-verify`
- [x] **Core 4 / coding standards Testing**: unit tests for config, pricing, response parsing, error classification; integration-level unit test through `processValidationJob`; e2e = experiment + prod verification on another machine (FC-2)
- [x] **Backend IX "prefer full TypeScript"**: new module in TypeScript
- [x] **Backend IX "hard-coded limits → env"**: model and location from env
- [x] **CLAUDE.md "Ask first" — new dependency, production config**: D1, D2 approved 2026-11-09
- [x] **Coding standards "one shared implementation"**: `scripts/test-transform-direct.js` duplicates the model call; the experiment script imports the new module instead of copying it

**Violations Found**: none
**Remediation**: n/a

## Project Structure

### Documentation (this feature)
```
specs/009-image-transformation-scaling/
├── spec.md                  # Feature spec with delivery stages
├── research.md              # §9 added: SDK and pricing findings for stage 1
├── migration-analysis.md    # Model / endpoint / runtime analysis
├── plan-stage-1.md          # This file
├── quickstart-stage-1.md    # Verification and rollout runbook (other machine / Cloud Shell)
└── tasks-stage-1.md         # Next: /tasks
```

### Source Code (`city-alert-backend/`)
```
src/services/
├── imageTransformation.ts        # NEW — config, client, model call, response parsing, pricing, error classification
├── validationProcessor.js        # MODIFIED — uses imageTransformation; semaphore + retry stay
└── transformationProcessor.js    # DELETED — not imported anywhere
scripts/
└── experiment-image-models.js    # NEW — Cloud Shell experiment
__tests__/unit/services/
├── imageTransformation.test.ts   # NEW
└── validationProcessor.test.js   # MODIFIED — mocks the new module instead of @google-cloud/vertexai
.github/workflows/deploy-prod.yml # MODIFIED — TRANSFORM_MODEL, TRANSFORM_LOCATION
package.json / package-lock.json  # MODIFIED — @google/genai ^3.0.0
docs/photo-validation-api.md      # MODIFIED — model, location, env vars
```

**Structure Decision**: single backend repo; new code next to the existing services.

---

## Phase 0: Research (done)

Findings in `research.md` §9:
- §9.1 SDK version: `@google/genai` 3.0.0 (2026-11-06) needs Node ≥ 22 → stage 0b moves the backend to Node 24; `^2.32.0` is the fallback.
- §9.2 Client and call shape, `global` base URL, explicit `project`/`location` (SDK would otherwise read `GOOGLE_CLOUD_PROJECT` / `GOOGLE_CLOUD_LOCATION`).
- §9.3 Errors: `ApiError` with numeric `status` and a JSON message; timeout aborts the fetch (`AbortError`), which today's `isTimeoutError` does not recognise.
- §9.4 SDK retry is off unless `httpOptions.retryOptions` is passed — keep it off in stage 1 so the existing semaphore retry is the only retry.
- §9.5 Usage metadata: `candidatesTokensDetails` splits output by modality; `thoughtsTokenCount` exists for 3.x models.
- §9.6 Prices (third-party, to be confirmed on the official page during rollout).

No open NEEDS CLARIFICATION.

## Phase 1: Design

### 1. Module `src/services/imageTransformation.ts`

Exports:

| Export | Purpose |
|--------|---------|
| `getTransformationConfig(env = process.env)` | `{ project, model, location, timeoutMs }`; `model = env.TRANSFORM_MODEL \|\| 'gemini-2.5-flash-image'`; `location = env.TRANSFORM_LOCATION \|\| env.VERTEX_AI_LOCATION \|\| 'us-central1'`; `project = env.GOOGLE_CLOUD_PROJECT_ID`; `timeoutMs = 240000` |
| `generateTransformedImage({ prompt, imageBytes, model?, location? })` | one model call; `model` / `location` default to `getTransformationConfig()` (overrides used only by the experiment script); returns `{ imageBuffer, model, location, usageMetadata }`; throws on missing candidates / parts / image data (messages as today) |
| `calculateTransformationCost(model, usageMetadata)` | `{ input, output, total, currency: 'USD' }` rounded to 6 decimals, or `null` + `logger.warn` for a model not in the table |
| `isRateLimitError(err)` | today's checks **plus** `err.status === 429` |
| `isTimeoutError(err)` | today's checks **plus** `err.name === 'AbortError' \|\| err.name === 'TimeoutError'` |

Client: lazily created `GoogleGenAI({ vertexai: true, project, location })`, cached per location (config read on first use, so tests can set env before calling). Request:

```js
ai.models.generateContent({
  model,
  contents: [{ role: 'user', parts: [{ text: prompt }, { inlineData: { mimeType: 'image/jpeg', data: base64 } }] }],
  config: {
    responseModalities: ['TEXT', 'IMAGE'],
    httpOptions: { timeout: timeoutMs },   // no retryOptions → SDK does not retry
  },
});
```

Image part: first `part.inlineData?.data` in `candidates[0].content.parts` (the `_image._image_bytes` branch of the old SDK is dropped).

Price table (USD per 1M tokens; research §9.6):

| Model | Input | Text / thinking output | Image output |
|-------|-------|------------------------|--------------|
| `gemini-2.5-flash-image` | 0.30 | 2.50 | 30.00 |
| `gemini-3.1-flash-lite-image` | 0.25 | 1.50 | 30.00 |

Output cost = image tokens × image rate + (text tokens + `thoughtsTokenCount`) × text rate, where image / text tokens come from `candidatesTokensDetails` by `modality`. Without details, all `candidatesTokenCount` is priced as image output (conservative; the image is the dominant part).

Startup log once: `Image transformation: model=…, location=…`.

### 2. Changes in `src/services/validationProcessor.js`

- Remove `import { VertexAI } …` and the module-level `vertexAI` client (used only by `transformImage`).
- `transformImage()` keeps download, Sharp PNG→JPEG, GCS upload and signed URL; the model call and parsing go to `generateTransformedImage()`.
- `usage` object keeps today's shape: `provider: 'vertex-ai-gemini-image'`, `model` = the model actually used, token counts from `usageMetadata`, `cost` from `calculateTransformationCost()`. Additionally `location` (new field, additive).
- `isRateLimitError` / `isTimeoutError` imported from the new module; `TransformationSemaphore`, `transformImageWithSemaphore`, `getTransformationQueueSnapshot`, `MAX_TRANSFORM_ATTEMPTS`, cooldown unchanged.

### 3. Data model / contracts

- **No schema change.** `result_json.transformationUsage` / `usage_json` keep their fields; `location` is added; `cost` may be `null` for an unpriced model.
- **No API change.** `/v1/photo/validate/*` and `/v1/workspace/transformations*` responses unchanged in shape. Consumers checked: `city-alert/hooks/usePhotoValidationPolling.ts:17` (`transformationUsage?: any`), `workspaceService.js:1211`, `:1307` (pass-through). The workspace must render `usage.cost = null` without crashing — checked statically in tasks.
- Hence no `data-model.md` and no `contracts/` for this stage.

### 4. Experiment script `scripts/experiment-image-models.js` (Cloud Shell only)

- Input: `--images <dir>` (JPEGs), `--prompts <file.json>` (`[{ id, prompt }]`), `--models gemini-2.5-flash-image,gemini-3.1-flash-lite-image`, `--levels 1,3,5,10`, `--location global` (per model: 2.5 also on `us-central1` for comparison).
- Uses `generateTransformedImage()` from the new module (no duplicated call code); env overrides per run.
- For each model × level: fires `level` calls at once, records per call latency, success / HTTP status / error message, token usage, cost.
- Output: `scripts/results/experiment-<timestamp>/` (already git-ignored): images `<model>/<level>-<n>.jpg`, `results.csv`, `summary.md` (per model × level: success count, 429 count, p50 / max latency, total cost).
- Prints the expected number of calls and estimated cost and waits for `--yes` before running.
- Default run: 2 models × (1+3+5+10) calls ≈ 38 calls ≈ **$1.4**.

### 5. `deploy-prod.yml`

- Step env: `TRANSFORM_MODEL: ${{ vars.TRANSFORM_MODEL }}`, `TRANSFORM_LOCATION: ${{ vars.TRANSFORM_LOCATION }}`.
- In the run script: `TR_MODEL="${TRANSFORM_MODEL:-gemini-2.5-flash-image}"`, `TR_LOC="${TRANSFORM_LOCATION:-us-central1}"`, appended to `--set-env-vars` as `TRANSFORM_MODEL=$TR_MODEL,TRANSFORM_LOCATION=$TR_LOC`.
- With no GitHub variables set, the deploy reproduces today's behaviour (TC-12). Switching = setting the two repository variables and re-running the workflow (or changing them on the Cloud Run revision; the workflow value wins on the next deploy).

### 6. Stack constitution

`constitution-backend.md` §1.1: row for `@google/genai` (image transformation), feature-specific config `TRANSFORM_MODEL`, `TRANSFORM_LOCATION`. Done together with this plan.

### Post-design Constitution Check

Unchanged — no new violations.

## Phase 2: Task Planning Approach

*Executed by `/tasks` → `tasks-stage-1.md`.*

- Tests first: `imageTransformation.test.ts` (config defaults / overrides, pricing incl. modality split and unknown model, response parsing, error classification with `ApiError`-like and `AbortError`-like objects, request shape incl. no `retryOptions`), update `validationProcessor.test.js` mocks, add a test that `transformationUsage` carries the configured model and cost.
- Then: dependency install, new module, `validationProcessor.js` refactor, delete `transformationProcessor.js` (and `package.json` scripts that reference removed files, if any), experiment script, workflow change, docs.
- Static checks on the development machine: `npm run typecheck`, `npm test` (offline, network blocked), lint if available.
- Last tasks are hand-offs, not executed here: Cloud Shell experiment, TC-9 review, prod rollout per `quickstart-stage-1.md`.

## Dependencies Analysis

### Prerequisites

| Dependency | Source | Status | Notes |
|------------|--------|--------|-------|
| Stage 0b — backend on Node 24 | spec §7 | Required for `^3` | otherwise fallback `^2.32.0` |
| Vertex AI API + Cloud Run service account with `aiplatform.user` | existing | Required | already used for transformation; `global` uses the same permission |
| `gemini-3.1-flash-lite-image` available to the project on `global` | Google | Required | confirmed by the experiment (404 = not available) |
| GitHub repository variables `TRANSFORM_MODEL`, `TRANSFORM_LOCATION` | repo settings | Optional | unset = today's behaviour |
| Cloud Shell with repo checkout and `npm ci` | user | Required for experiment | Node ≥ 20 |

### Provides

| Output | Used By | Description |
|--------|---------|-------------|
| `imageTransformation.ts` | Stage 2 internal endpoint | same model call reused by the Cloud Tasks handler |
| `isRateLimitError` / `isTimeoutError` for the new SDK | Stage 2 | map to retryable HTTP status codes |
| Experiment results (429 behaviour, latency) | Stage 2 | queue `maxConcurrentDispatches` / `maxDispatchesPerSecond` |

---

## Work Streams

- [x] [API] — new module, `validationProcessor.js`
- [ ] [UI] — none (workspace only checked statically for `cost: null`)
- [ ] [DB] — none
- [x] [TEST] — unit tests; experiment script
- [x] [INFRA] — `deploy-prod.yml`, GitHub variables

[TEST] unit tests are written before [API] code; [INFRA] is independent; the experiment script depends on the new module.

---

## Complexity Tracking

Not needed — no constitution violations.

---

## Use Case Specific NFRs

### Reliability
| Requirement | Target | Measurement |
|-------------|--------|-------------|
| Deploy with defaults | identical model / location / result fields as before | TC-12 in prod logs (`model=gemini-2.5-flash-image, location=us-central1`) |
| Rollback | env change only, no code deploy | TC-13 |

### Cost
| Requirement | Target | Measurement |
|-------------|--------|-------------|
| Stored cost per image | within ±10 % of list price | compare `transformationUsage.cost.total` with ~$0.034 / ~$0.039 |

---

## Acceptance Criteria

*No BRD for this feature; criteria trace to `spec.md` FR / NFR / TC and to stage-specific IMPL items.*

### Model and configuration
- [FR-001] `TRANSFORM_MODEL` and `TRANSFORM_LOCATION` select model and location; `VERTEX_AI_LOCATION` remains the fallback for location and keeps working for validation
- [FR-008] Transformation uses `@google/genai`; `validationProcessor.js` no longer imports `@google-cloud/vertexai`
- [NFR-004] Without new variables, prod behaves as before (TC-12)
- [009-S1-IMPL-01] `@google/genai` `^3.0.0` on Node 24 (fallback `^2.32.0` only if stage 0b is not in prod)
- [009-S1-IMPL-02] SDK retry disabled (no `retryOptions`); the semaphore retry remains the only retry

### Errors
- [009-S1-IMPL-03] 429 from the new SDK (`ApiError.status === 429`) is treated as rate limit (cooldown + re-queue as today)
- [009-S1-IMPL-04] SDK timeout (`AbortError`) is treated as timeout (re-queue as today)
- [009-S1-IMPL-05] Missing candidates / parts / image data fail without retry, same messages as today

### Cost
- [FR-006] `transformationUsage.cost` computed from the price table of the model used (TC-8)
- [009-S1-IMPL-06] Unknown model → `cost: null` and a warning log; workspace still renders the job

### Verification
- [TC-14] Experiment run in Cloud Shell; `summary.md` shows success / 429 / latency per model and level, and the exact error text of failures (Q3)
- [TC-9] User accepts `gemini-3.1-flash-lite-image` output quality
- [TC-13] Prod switched to `gemini-3.1-flash-lite-image` / `global`; reverting the variables restores the old model

### Cleanup
- [009-S1-IMPL-07] `src/services/transformationProcessor.js` deleted; no references left
- [009-S1-IMPL-08] `docs/photo-validation-api.md` and `.ai_project_memory/architecture.md` name the configurable model / location

---
*Based on Constitution - See `../../.ai_project_memory/constitution.md`*
