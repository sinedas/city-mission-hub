# Tasks: 009 Stage 1 — Image Model Migration

**Input**: `plan-stage-1.md`, `spec.md` §7 Stage 1, `research.md` §9, `quickstart-stage-1.md`
**Prerequisite**: Stage 0b (backend on Node 24) — delivered separately, not part of these tasks.
**Repo**: all paths relative to `city-alert-backend/` unless stated otherwise.

## Format: `- [ ] [ID] [P?] [STREAM] Description`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[STREAM]**: `[INFRA]`, `[TEST]`, `[API]`, `[DOC]`, `[HANDOFF]` (from `plan-stage-1.md` Work Streams; `[HANDOFF]` = done by the user on the other machine / Cloud Shell / GitHub)
- Stage 1 serves one user story (operator: transformations keep working on the new model, correct cost), so no `[US]` labels.

## Rules for the Development Machine (FC-2)

- No calls to the backend or GCP. No `gcloud`, no scripts from `scripts/` that hit Vertex / GCS / the API.
- Unit tests may run **offline only**: `NODE_OPTIONS="--require <scratchpad>/block-net.cjs" npm test -- <pattern>`. Report what ran and that no outside connection was attempted.
- `npm install` is allowed (D1).
- Do not open or print `.env*` files.
- User commits; Conventional Commits; never `--no-verify`.

---

## Phase 1: Setup

- [X] T001 [INFRA] Check prerequisite stage 0b statically: `Dockerfile` has `FROM node:24-alpine`, `.github/workflows/deploy-prod.yml` has `node-version: '24'`. If yes → T002 uses `@google/genai@^3.0.0`. If not → stop and ask the user whether to wait for 0b or use the fallback `^2.32.0` (research §9.1).
- [X] T002 [INFRA] Run `npm install @google/genai@^3.0.0` in `city-alert-backend/` (updates `package.json`, `package-lock.json`). Confirm `node -p "require('./node_modules/@google/genai/package.json').version"` prints 3.x. Do **not** remove `@google-cloud/vertexai` (still used by `src/services/geminiValidator.js`).
- [X] T003 [P] [INFRA] Create the offline-test preload in the session scratchpad (not in the repo): `block-net.cjs` that throws on `net.Socket.prototype.connect` / `dns.lookup` for any non-loopback host. Used by every test run below.

## Phase 2: Tests First (must fail before Phase 3)

- [X] T004 [TEST] Create `__tests__/unit/services/imageTransformation.test.ts`, `describe('getTransformationConfig')`: (a) no env → `model 'gemini-2.5-flash-image'`, `location 'us-central1'`, `timeoutMs 240000`; (b) only `VERTEX_AI_LOCATION=europe-west4` → location `europe-west4`; (c) `TRANSFORM_LOCATION=global` wins over `VERTEX_AI_LOCATION`; (d) `TRANSFORM_MODEL=gemini-3.1-flash-lite-image` → that model; (e) `project` from `GOOGLE_CLOUD_PROJECT_ID`. Pass an env object as argument, do not mutate `process.env`. Traces TC-12, TC-13, FR-001.
- [X] T005 [TEST] Same file, `describe('calculateTransformationCost')`: (a) `gemini-3.1-flash-lite-image`, `promptTokenCount 1200`, `candidatesTokensDetails [{modality:'IMAGE',tokenCount:1120},{modality:'TEXT',tokenCount:20}]`, `thoughtsTokenCount 100` → input `1200×0.25/1e6`, output `1120×30/1e6 + 120×1.50/1e6`, total = sum, all rounded to 6 decimals, `currency 'USD'`; (b) same for `gemini-2.5-flash-image` with its rates (0.30 / 2.50 / 30.00); (c) no `candidatesTokensDetails` → all `candidatesTokenCount` at image rate; (d) empty `usageMetadata` → zeros; (e) unknown model → returns `null` and the module logger's `warn` is called once (mock `src/utils/logger.js`). Traces FR-006, TC-8, 009-S1-IMPL-06.
- [X] T006 [TEST] Same file, `describe('generateTransformedImage')` with `jest.unstable_mockModule('@google/genai', …)` exposing `GoogleGenAI` whose instance has `models.generateContent = mockGenerateContent`: (a) client constructed with `{ vertexai: true, project, location }` from config; (b) request has `model`, `contents[0].parts = [{ text: prompt }, { inlineData: { mimeType: 'image/jpeg', data: <base64 of imageBytes> } }]`, `config.responseModalities ['TEXT','IMAGE']`, `config.httpOptions.timeout 240000` and **no** `httpOptions.retryOptions`; (c) returns `imageBuffer` decoded from the first part with `inlineData.data`, plus `model`, `location`, `usageMetadata`; (d) `model` / `location` overrides change the call and construct a second client for the other location, while the same location reuses the cached client; (e) errors keep today's messages: no candidates → `'No candidates in transformation response'`, no parts → `'No parts in transformation response'`, no inline data → `'No image data in transformation response parts'`. Traces FR-008, 009-S1-IMPL-02, 009-S1-IMPL-05.
- [X] T007 [TEST] Same file, `describe('error classification')`: `isRateLimitError` true for `{ name:'ApiError', status:429 }`, for a message containing `RESOURCE_EXHAUSTED`, for `{ code: 429 }`; false for `{ status: 400 }`. `isTimeoutError` true for `{ name:'AbortError' }`, `{ name:'TimeoutError' }`, `{ cause: { code:'UND_ERR_HEADERS_TIMEOUT' } }`, message `'fetch failed'`; false for a plain `Error('boom')`. Traces 009-S1-IMPL-03, 009-S1-IMPL-04.
- [X] T008 [TEST] Update `__tests__/unit/services/validationProcessor.test.js`: replace the `@google-cloud/vertexai` mock with `jest.unstable_mockModule('../../../src/services/imageTransformation.js', …)` exporting mocked `generateTransformedImage`, `calculateTransformationCost`, `getTransformationConfig`, and the real-logic-equivalent `isRateLimitError` / `isTimeoutError` (or `jest.requireActual`-style re-export). Existing tests must keep passing unchanged otherwise.
- [X] T009 [TEST] In the same file add `describe('background transformation')`: immediate mode, passed validation, `transformation_prompt` set; mocks — `node-fetch` (download `ok` with an `arrayBuffer`, upload PUT `ok`), `sharp` chain (`jpeg().toBuffer()`), `generateUploadSignedUrl` / `generateDownloadSignedUrl`, `getJobById` returning the job with `result_json`, `generateTransformedImage` returning `{ imageBuffer, model:'gemini-3.1-flash-lite-image', location:'global', usageMetadata }`, `calculateTransformationCost` returning a fixed cost. Flush with `await new Promise(setImmediate)` (repeat until the call happens). Assert the final `updateJobStatus` call has `transformation_status:'completed'` and `result_json.transformationUsage` = `{ provider:'vertex-ai-gemini-image', model:'gemini-3.1-flash-lite-image', location:'global', inputTokens, outputTokens, totalTokens, cost }`. Add one case where `generateTransformedImage` rejects with `{ name:'ApiError', status:429 }` twice → `transformation_status:'failed'` after 2 attempts (use fake timers or mock the 30 s cooldown). Traces TC-8, TC-12, 009-S1-IMPL-03.
- [X] T010 [TEST] Run offline: `NODE_OPTIONS="--require <scratchpad>/block-net.cjs" npm test -- imageTransformation validationProcessor`. Expected: new tests fail (module missing / old mocks). Record the failure summary.

## Phase 3: Core Implementation

- [X] T011 [API] Create `src/services/imageTransformation.ts` with `getTransformationConfig(env = process.env)` per plan §1 (defaults, fallback order `TRANSFORM_LOCATION → VERTEX_AI_LOCATION → 'us-central1'`, `timeoutMs = 240000`) and a namespaced logger `getLogger('imageTransformation')` from `src/utils/logger.js`.
- [X] T012 [API] In `src/services/imageTransformation.ts` add `MODEL_PRICING` (per 1M tokens: `gemini-2.5-flash-image` 0.30 / 2.50 / 30.00; `gemini-3.1-flash-lite-image` 0.25 / 1.50 / 30.00, comment that the 3.1 row must be confirmed on the official pricing page — quickstart step 4) and `calculateTransformationCost(model, usageMetadata)` per plan §1 (modality split, thinking tokens at text rate, fallback to image rate, `null` + warn for unknown model, 6-decimal rounding).
- [X] T013 [API] In `src/services/imageTransformation.ts` add the client cache (one `GoogleGenAI` per location, created on first use) and `generateTransformedImage({ prompt, imageBytes, model, location })` per plan §1: request shape, `httpOptions: { timeout }`, no `retryOptions`, parsing of `candidates[0].content.parts` (first `inlineData.data`), same error messages as today, one INFO log per client creation `Image transformation client: location=…` and per call `model=…, location=…`.
- [X] T014 [API] In `src/services/imageTransformation.ts` add `isRateLimitError(err)` (today's checks from `validationProcessor.js:97` plus `err.status === 429`) and `isTimeoutError(err)` (today's checks from `validationProcessor.js:104` plus `err.name === 'AbortError' || err.name === 'TimeoutError'`).
- [X] T015 [API] Refactor `src/services/validationProcessor.js`: remove `import { VertexAI }` and the module-level `vertexAI` client; remove local `isRateLimitError` / `isTimeoutError` and import them from `./imageTransformation.js`; in `transformImage()` replace the model call and response parsing (`:162–227`) with `generateTransformedImage({ prompt, imageBytes })`; keep download, Sharp PNG→JPEG, upload, signed URL; build `usage` with `model` / `location` from the result and `cost` from `calculateTransformationCost()`, keeping `provider:'vertex-ai-gemini-image'` and the token fields (`promptTokenCount`, `candidatesTokenCount`, `totalTokenCount`). Semaphore, attempts, cooldown and `getTransformationQueueSnapshot()` unchanged. Keep existing `console.log` style in this file.
- [X] T016 [P] [API] Delete `src/services/transformationProcessor.js`. Remove or correct references in `src/use2/readme.md`, `scripts/DIRECT_TESTING.md` and `package.json` if they point to the deleted file (`grep -rn "transformationProcessor"` outside `node_modules` / `dist` must return nothing). Leave `scripts/test-transform-direct.js` / `test-vertex-direct.js` as they are (stage 3 cleanup).
- [X] T017 [API] Run offline: `npm run typecheck` and `NODE_OPTIONS="--require <scratchpad>/block-net.cjs" npm test`. All unit tests green; output pristine (no unexpected warnings or error logs — expected error logs in tests must be asserted). Fix until green.

## Phase 4: Experiment Script

- [X] T018 [TEST] Create `scripts/experiment-image-models.js` per plan §4: CLI args `--images`, `--prompts`, `--models`, `--levels`, `--location`, `--yes`; without `--yes` print planned call count and estimated cost (`calls × 0.04` USD upper bound) and exit 0; for each model × level fire `level` parallel `generateTransformedImage()` calls with `{ model, location }` overrides (import `../src/services/imageTransformation.js` — NodeNext style, `tsx` resolves it to the `.ts` file; run as `npx tsx scripts/experiment-image-models.js …`); record per call latency, ok / HTTP status / `err.message`, usage and `calculateTransformationCost()`; write images (Sharp → JPEG) to `scripts/results/experiment-<timestamp>/<model>/<level>-<n>.jpg`, `results.csv`, `summary.md`. Export pure helpers `parseArgs`, `planRuns`, `summarizeResults`; run `main()` only when executed directly. Header comment: Cloud Shell only, never on the development machine, photos must not be committed.
- [X] T019 [TEST] Create `__tests__/unit/scripts/experimentImageModels.test.js` for the pure helpers: `parseArgs` defaults and lists; `planRuns` count for 2 models × levels `1,3,5,10` = 38; `summarizeResults` per model × level gives success count, 429 count, other errors, p50 / max latency, total cost. Mock `../../../src/services/imageTransformation.js` so importing the script makes no calls.
- [X] T020 [TEST] Check that `quickstart-stage-1.md` step 3 matches the final CLI of the script (already `npx tsx scripts/experiment-image-models.js …`). Run offline tests again (T017 command) — green.

## Phase 5: Deploy Configuration

- [X] T021 [P] [INFRA] Edit `.github/workflows/deploy-prod.yml` per plan §5: step env `TRANSFORM_MODEL: ${{ vars.TRANSFORM_MODEL }}`, `TRANSFORM_LOCATION: ${{ vars.TRANSFORM_LOCATION }}`; in the run script `TR_MODEL="${TRANSFORM_MODEL:-gemini-2.5-flash-image}"`, `TR_LOC="${TRANSFORM_LOCATION:-us-central1}"`; append `,TRANSFORM_MODEL=$TR_MODEL,TRANSFORM_LOCATION=$TR_LOC` to `--set-env-vars`. Do not change any other flag or variable. Validate YAML syntax locally (e.g. `python3 -c "import yaml,sys; yaml.safe_load(open(sys.argv[1]))" .github/workflows/deploy-prod.yml` if PyYAML is present; otherwise careful review).

## Phase 6: Documentation

- [X] T022 [P] [DOC] Update `docs/photo-validation-api.md`: transformation model and location are configurable (`TRANSFORM_MODEL`, `TRANSFORM_LOCATION`, defaults, fallback to `VERTEX_AI_LOCATION`); `transformationUsage` gains `location`; `cost` may be `null` for an unpriced model.
- [X] T023 [P] [DOC] Update `city-alert-ai/.ai_project_memory/architecture.md` data-flow line "Vertex AI gemini-2.5-flash-image (image transformation)" → configurable model (`gemini-3.1-flash-lite-image` on `global` after rollout).
- [X] T024 [P] [DOC] Update `README.md` (backend) environment variable section, if one exists, with `TRANSFORM_MODEL` and `TRANSFORM_LOCATION` (no values from `.env` files).
- [X] T025 [DOC] Mark completed tasks `[X]` in this file; add a short "Implementation notes" section at the end (files changed, offline test command and result, anything deviating from the plan). Update `spec.md` status line for stage 1 to "implemented, awaiting verification".

## Phase 7: Hand-off (done by the user — not on the development machine)

- [X] T026 [HANDOFF] Cloud Shell: `quickstart-stage-1.md` §1 (checkout, Node ≥ 22, `npm ci`, typecheck, tests).
- [X] T027 [HANDOFF] Cloud Shell: §2–3 experiment. Record results (429 per level, exact error text → Q3, latency) in `spec.md` Clarifications (Round 3).
- [X] T028 [HANDOFF] TC-9: user reviews images and decides go / no-go for `gemini-3.1-flash-lite-image`.
- [ ] T029 [HANDOFF] §4: confirm the official price; if different, update `MODEL_PRICING` (back on the development machine) and re-run T017.
- [X] T030 [HANDOFF] §5: deploy with defaults; check TC-12 in logs and workspace.
- [X] T031 [HANDOFF] §6: set GitHub variables, redeploy; check TC-13.
- [ ] T032 [HANDOFF] §7: observe one week; stage 1 done → update `spec.md` and project memory.

---

## Dependencies

### Task Dependencies

- T001 → T002 → T006, T008, T009 (need the SDK installed for type-only imports in tests)
- T003 → every test run (T010, T017, T020)
- T004–T007 (one file, sequential) → T010
- T008 → T009 → T010
- T010 → T011 → T012 → T013 → T014 (one file, sequential) → T015 → T017
- T016 independent of T011–T015, before T017
- T017 → T018 → T019 → T020
- T021, T022, T023, T024 independent of each other; T022 after T015 (final field names)
- T025 after T017–T024
- T026 needs all code tasks committed and pushed by the user; T026 → T027 → T028 → T029 → T030 → T031 → T032

### Work Stream Dependencies

- [TEST] tests before [API] implementation
- [INFRA] T021 independent; [DOC] after [API]
- [HANDOFF] after everything else

## Parallel Execution Examples

```
# After T002:
T003 (preload)  |  T004–T007 (imageTransformation.test.ts)  |  T008–T009 (validationProcessor.test.js)

# After T015:
T016 (delete file)  |  T021 (workflow)  |  T022 / T023 / T024 (docs)
```

## Task Completeness Checklist

- [x] FR-001 → T004, T011, T015, T021
- [x] FR-006 → T005, T012, T015
- [x] FR-008 → T002, T006, T013, T015
- [x] TC-8 → T005, T009; TC-12 → T004, T009, T030; TC-13 → T004, T031; TC-14 → T018, T027; TC-9 → T028
- [x] 009-S1-IMPL-01…08 → T002, T006, T007, T009, T012, T016, T022, T023
- [x] Unit tests for all new logic; experiment helpers tested; e2e = hand-off T026–T032

---

## Implementation Notes (2026-11-09)

**Status**: T001–T025 done on the development machine; T026–T032 are hand-offs for the user.

**Files (`city-alert-backend/`)**
- NEW `src/services/imageTransformation.ts` — config, client cache per location, model call, price table, error classification
- NEW `__tests__/unit/services/imageTransformation.test.ts` (21 tests)
- NEW `scripts/experiment-image-models.js` + `__tests__/unit/scripts/experimentImageModels.test.js` (6 tests)
- MODIFIED `src/services/validationProcessor.js` — `@google-cloud/vertexai` removed; model call via `generateTransformedImage()`; `transformationUsage` gains `location`, `cost` from the price table
- MODIFIED `__tests__/unit/services/validationProcessor.test.js` — mocks the new module; new `background transformation` tests (success, 429 → retry → failed); expected `console.error` / `console.warn` now asserted instead of printed
- DELETED `src/services/transformationProcessor.js` (staged with `git rm`)
- MODIFIED `.github/workflows/deploy-prod.yml` — `TRANSFORM_MODEL` / `TRANSFORM_LOCATION` from repository variables, defaults = today
- MODIFIED `package.json`, `package-lock.json` — `@google/genai ^3.0.0` (installed 3.0.0)
- MODIFIED `docs/photo-validation-api.md`, `README.md`; `city-alert-ai/.ai_project_memory/architecture.md`; `quickstart-stage-1.md` step 3

**Offline test run**: `NODE_OPTIONS="--require <scratchpad>/block-net.cjs" npm test` → 381 passed, 16 skipped, 1 failed (pre-existing `archiveServiceReview` city filter, unrelated, same as before stage 0b). No outbound connection attempted. `npm run typecheck` clean. Experiment script dry run (no `--yes`, network blocked) prints 38 calls / $1.52.

**Deviations from the plan**
- T016: two historical mentions of `transformationProcessor.js` remain — a pasted 2025 error log in `src/use2/readme.md` and an analysis note in `plans/models_analysis.md`. Neither is a code reference; left unchanged.
- The model-call log is per call (`Image transformation: model=…, location=…`) plus one line per client creation, not a single startup line.
- Experiment script has an extra `--pause-seconds` (default 30) between batches, so one level's 429s do not affect the next level.
- `responseModalities: ['TEXT','IMAGE']` is now sent explicitly (the old SDK call sent none); it should be confirmed by the experiment (T027) for both models.
- Older `validationProcessor` tests still start background transformations that run into later tests (they predate this change); new tests filter by their own job ID.
- Added after a prod failure on 2026-11-09 (`london.json` Tower Bridge prompt, job `iSf2ycJm8OQzotwxisgM-`: model answered in ~7 s with no image part): the no-image errors now include `finishReason`, `finishMessage`, `promptFeedback.blockReason` and the model's text, so the cause (safety block vs. refusal) shows in the log. Test added (22 tests in `imageTransformation.test.ts`).
- **2026-11-09 hand-off status:** T026–T028 done informally on the other machine (local backend + manager, not the Cloud Shell script): 3.1 Flash-Lite too simple, 3.1 Flash Image accepted (~10 s). T030/T031 merged: code default changed to `gemini-3.1-flash-image` / `global`, deployed to prod and working. Open: T029 (official price check), T032 (observe one week, until ~2026-11-16).
