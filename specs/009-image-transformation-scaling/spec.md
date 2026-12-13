# Image Transformation Scaling Specification

**Feature Branch**: `009-image-transformation-scaling`
**Created**: 2026-11-03
**Updated**: 2026-11-13 (target chain in prod, image-only output, open items in stage 1)
**Status**: Done (product owner, 2026-12-08) — new Gemini model in prod since 2026-11-09 (`gemini-3.1-flash-image` on `global`), `TRANSFORM_TARGETS` chain 2026-11-12, `responseModalities: ['IMAGE']` committed `4a69094` 2026-11-13 and deployed. Stage 2 (Cloud Tasks dispatch, `plan-stage-2.md`) not started: kept as a later idea, tracked as platform audit item 24. (status updated 2026-12-08)
**Priority**: High (current model retires 2027-03-15)
**Input**: User description: "Two parallel `gemini-2.5-flash-image` calls from my account fail — the second throws an error; I worked around it with a semaphore, but that will not scale. Rethink transformations: add priorities (paid mission first, free not), consider scenarios where transformed photos arrive later, experiment with `location: 'global'`. Check whether Gemini 3.1 Flash-Lite Image has the same problems." (2026-11-03) — "Work iteratively: stage 1 migrate to the new model, test on the other computer, deploy to prod; stage 2 Cloud Tasks, test that everything works with several Cloud Run instances. Specify together with delivery stages." (2026-11-09)

Findings and sources: `research.md` (quota model, options, cost) and `migration-analysis.md` (model status, `global` endpoint, runtime options, scaling) in the same folder.

Run logs (`images*.log`, `prod.log`, `error.log`) were not carried over to the hub (2026-12-03); the excerpts and numbers below are what counts. The raw files stay in the archive `city-alert-ai/specs/009-image-transformation-scaling/`.

---

## 1. Primary User Story

As a **player of a paid mission**, I want my transformed photo to be ready when the game shows it, even when many players are playing at the same time.

As a **player of a free mission**, I want my transformed photo to arrive before the task that shows it, even if it takes longer than for paid missions.

As the **operator**, I want transformations to keep working on the new model after 2027-03-15, with more than one backend instance and across deploys, and I want the stored transformation cost to be correct.

## 2. Details

**Problem:**
- `gemini-2.5-flash-image` is deprecated and retires on 2027-03-15. Its replacement, `gemini-3.1-flash-lite-image`, is served only on the `global` endpoint.
- Prod calls the model in `us-central1` (`deploy-prod.yml` never sets `VERTEX_AI_LOCATION`, so the code default applies). A second parallel call fails (assumed 429 `RESOURCE_EXHAUSTED`).
- The workaround — an in-memory semaphore (`VERTEX_AI_MAX_CONCURRENT=1`) with one retry after a fixed 30 s — runs via `setImmediate()` after the HTTP response. Cloud Run throttles CPU outside requests, the queue is lost on scale-down or deploy, the limit is per instance, and the order is strictly FIFO.
- The stored transformation cost is ~24× too low.

**Decision direction:**
1. Migrate to `gemini-3.1-flash-lite-image` on `global` via `@google/genai`. `global` is acceptable: photos are already processed outside the EU today (`migration-analysis.md` §3).
2. Run each transformation as its own HTTP request to the existing backend, dispatched by **Cloud Tasks**. Cloud Tasks provides the global concurrency limit, retries with backoff and survival across deploys; the transformation code stays in the backend.
3. Priorities through two Cloud Tasks queues with separate capacity (paid / needed now vs free / needed later).
4. Every change ships behind an environment variable whose default keeps today's behaviour, because nothing can be run or tested on the development machine.

**Requirement Conflicts:** Requirement conflict check completed – no conflicts found (checked against specs 001–008 and `specs/main` on 2026-11-03; re-checked for the Cloud Tasks change on 2026-11-09). Related: architecture note "Photo Validation — Async Transformation" (`.ai_project_memory/architecture.md`): `transformedUrl` stays eventually consistent; this feature relies on that.

## 3. Workflow

**Business Workflow (target, after stage 2):**
- Step 1: A player submits a photo. The backend validates it and responds immediately (unchanged, `immediateValidationResponse=true`).
- Step 2: If validation passed and the task has a transformation prompt, the backend sets `transformation_status = 'pending'` and creates a Cloud Tasks task with the job ID.
- Step 3: Cloud Tasks calls `POST /internal/transform/:jobId` on the backend, never exceeding the queue's concurrency limit, whichever instance receives it.
- Step 4: The endpoint verifies the caller, claims the job, creates a fresh signed URL for the original, calls the model and saves the result into `result_json` as today.
- Step 5: On 429 or timeout the endpoint returns an error status; Cloud Tasks retries with exponential backoff. After the last attempt the job is marked `failed`.
- Step 6: The app picks up `transformedUrl` when the referencing task is opened (`useTransformedImageFetch`, unchanged).

**Test Cases / Acceptance Scenarios:**

*Stage 1 — model migration*
- **TC-9:** Model quality – Given the transformation prompts of live missions and real player photos, when transformed with `gemini-3.1-flash-lite-image` on `global`
    - then the user accepts the results as equal or better than `gemini-2.5-flash-image`
    {Source: User, ID: Q-model}
- **TC-8:** Correct cost – Given a completed transformation with known token usage, when `transformationUsage.cost` is stored
    - then it matches the price table of the model that was used (~$0.034 per 1K image for `gemini-3.1-flash-lite-image`, ~$0.039 for `gemini-2.5-flash-image`)
    {Source: AI/Specify, ID: N/A}
- **TC-12:** Safe defaults – Given a deploy of the stage 1 code without new environment variables, when a transformation runs
    - then it uses `gemini-2.5-flash-image` in the same location as before and produces the same result fields
    {Source: User, ID: Q-iterative}
- **TC-13:** Model switch by configuration – Given `TRANSFORM_MODEL=gemini-3.1-flash-lite-image` and `TRANSFORM_LOCATION=global`, when a transformation runs
    - then the new model on `global` is called and `transformationUsage.model` records it; reverting the variables restores the old model
    {Source: User, ID: Q-iterative}
- **TC-14:** Parallel calls – Given 1, 3, 5 and 10 parallel calls on `global` in the experiment
    - then latency and the number of 429 errors per level are recorded, and the exact error text of any failure is captured (answers Q3)
    {Source: AI/Specify, ID: N/A}

*Stage 2 — Cloud Tasks dispatch*
- **TC-6:** Global limit across instances – Given at least two backend instances and a queue limit of N, when more than N transformations are pending
    - then at most N model calls run at the same time across all instances, and requests are served by more than one instance
    {Source: User, ID: Q-instances}
- **TC-7:** Survives deploy – Given pending transformations, when the backend is redeployed or an instance is shut down mid-call
    - then every transformation still ends `completed` or `failed`; none stays `pending` or `processing`
    {Source: AI/Specify, ID: N/A}
- **TC-5:** Retry – Given the model returns 429 on the first attempts, when Cloud Tasks retries
    - then delays grow between attempts, the job is `pending` between attempts, and it ends `completed` once a call succeeds or `failed` after the last attempt
    {Source: AI/Specify, ID: N/A}
- **TC-10:** Duplicate delivery – Given the same task is delivered twice while the first call is still running or already completed
    - then the model is called only once and the second delivery returns success without changes
    {Source: AI/Specify, ID: N/A}
- **TC-11:** Endpoint protection – Given a request to `/internal/transform/:jobId` without a valid Cloud Tasks OIDC token for the expected service account
    - then it is rejected with 401/403 and nothing is transformed
    {Source: AI/Specify, ID: N/A}
- **TC-15:** Stuck claim – Given a job in `processing` whose claim is older than the claim timeout (worker died)
    - then the next delivery takes it over and completes it
    {Source: AI/Specify, ID: N/A}
- **TC-16:** Rollback – Given `TRANSFORM_DISPATCH=inline`, when a transformation is queued
    - then it runs in the background in-process as before stage 2
    {Source: User, ID: Q-iterative}

*Stage 4 — priorities*
- **TC-1:** Paid before free – Given the high queue has free capacity and the low queue is full, when a paid-mission transformation is queued
    - then it starts without waiting for the free-mission transformations
    {Source: User, ID: Q-priority}
- **TC-2:** Needed-now before needed-later – Given two free-mission transformations, one shown right after validation and one only in a later task
    - then the first goes to the high queue and the second to the low queue
    {Source: AI/Specify, ID: N/A}
- **TC-3:** No starvation – Given continuous paid traffic, when free-mission transformations are queued
    - then they are still processed within the low queue's own capacity
    {Source: AI/Specify, ID: N/A}
- **TC-4:** Priority not from the client – Given a request that claims a paid mission for a free mission
    - then the queue follows the backend's own paid/free decision
    {Source: AI/Specify, ID: N/A}

**Edge Cases:**
- Validation failed? No transformation is queued (unchanged).
- `immediateValidationResponse=false` (synchronous mode)? Transformation stays synchronous in the request, as today; not dispatched to Cloud Tasks.
- Signed URL of the original expired before the task runs? The endpoint creates a new one from the stored file name.
- Task creation fails (Cloud Tasks unavailable)? The job is marked `failed` with a logged error; the validation result stays intact.
- Model returns no image part? Fail without retry (non-retryable); the endpoint returns 2xx so Cloud Tasks does not retry, and the job is `failed`.
- `global` endpoint returns 404 for a model? Configuration error, not retried.
- Player reaches the referencing task before the image is ready? App shows the existing loading / fallback behaviour (unchanged).
- Mission JSON has no reference to the transformed image? Low queue; still transformed (archive / workspace).

---

## 4. Requirements

**Requirement Documents:**
- `research.md` – current implementation, quota model, options and cost
- `migration-analysis.md` – model status, `global` endpoint, runtime options, scaling behaviour

**Functional Requirements:**
- **FR-001**: Image transformation MUST be able to use `gemini-3.1-flash-lite-image` on the `global` endpoint. Model and location MUST be set by `TRANSFORM_MODEL` and `TRANSFORM_LOCATION`, separate from `VERTEX_AI_LOCATION` used by validation. Defaults keep today's model and location until the user switches them. {Source: User, ID: Q-model}
- **FR-002**: Every transformation MUST be assigned to a priority queue by the backend from (a) whether the mission is paid and (b) when the transformed image is first shown. The client MUST NOT be able to set it. {Source: User, ID: Q-priority}
- **FR-003**: Each priority MUST have its own capacity so that lower priorities keep progressing under continuous high-priority traffic. {Source: AI/Specify, ID: N/A}
- **FR-004**: Retries on 429 and timeout MUST use exponential backoff with a configurable maximum number of attempts (Cloud Tasks retry config). {Source: AI/Specify, ID: N/A}
- **FR-005**: The concurrency limit MUST hold across all backend instances, and queued transformations MUST survive restarts and deploys (Cloud Tasks dispatch to an internal backend endpoint). {Source: User, ID: Q-instances}
- **FR-006**: The stored transformation cost MUST use the price of the model actually used. {Source: AI/Specify, ID: N/A}
- **FR-007**: The workspace transformation view MUST keep working: it shows `pending`, `processing` and `failed` jobs from the DB, and detects stuck jobs from DB timestamps instead of the per-process snapshot. {Source: AI/Specify, ID: N/A}
- **FR-008**: Transformation MUST use `@google/genai` instead of `@google-cloud/vertexai`. {Source: AI/Specify, ID: N/A}
- **FR-009**: The internal transform endpoint MUST accept only requests with a valid Google OIDC token issued to the configured invoker service account, and MUST be idempotent per job. {Source: AI/Specify, ID: N/A}
- **FR-010**: Dispatch MUST be selectable by `TRANSFORM_DISPATCH=inline|cloud-tasks`, default `inline`, until stage 3 removes the inline path. {Source: User, ID: Q-iterative}

**Feature-Specific Non-Functional Requirements (NFRs):**
- **NFR-001**: No paid infrastructure beyond Cloud Tasks (free tier covers ~300k transformations/month) and normal Cloud Run request time.
- **NFR-002**: Dispatch MUST be smoothed with `maxDispatchesPerSecond` to stay within Google's DSQ guidance.
- **NFR-003**: Timeouts MUST satisfy: model timeout (240 s) < task dispatch deadline < Cloud Run request timeout (300 s), so that a running call is never retried in parallel.
- **NFR-004**: Each stage MUST be deployable with defaults equal to the previous stage's behaviour and rolled back by changing environment variables only.

**Out of Scope:**
- **Provisioned Throughput** – ~$2,000+/month for ~1 image per 48 s.
- **Gemini Developer API (AI Studio key)** – hard RPM, open `429 limit: 0` reports for the new model.
- **Postgres queue with an in-process poller** – needs CPU outside requests (`--no-cpu-throttling`) and own retry code; Cloud Tasks covers the same needs.
- **Separate Cloud Run service or function for transformations** – not needed at 1–2 instances; possible later by pointing the queue at another service.
- **Batch inference** – minutes to hours of latency.
- **EU-only processing** – would need `gemini-3.1-flash-image` on `eu` (~2× price); kept possible through `TRANSFORM_MODEL` / `TRANSFORM_LOCATION`.
- **Validation providers** – unchanged.
- **Privacy policy text on transfers outside the EEA** – existing gap (OpenAI), not created by this feature.

**Open Questions:**
- Q1: Is any transformed image shown right after validation, or only in later tasks / at the end? (stage 4)
- Q2: How does the backend decide "paid mission" for a job — `challengeCode` plus subscription / Montonio order / race code? `jobs` has no link to game or mission today. (stage 4)
- Q3: Exact error text of the failing second call — answered 2026-11-09: no failure; 5 parallel `gemini-3.1-flash-image` calls on `global` in the prod project, no 429 (load test, `images.log`).
- Q4: Volume — answered 2026-11-10: about 10 teams per day today; a future event with ~30 teams is possible but not planned now. Queue starts with 4 concurrent transformations (`maxConcurrentDispatches=4`); raise later from logs.
- Q5: Flex PayGo for the low queue? Needs verified prices. (after stage 4)
- Q7: Non-prod environment? — answered 2026-11-10: no; stage 2 is tested in prod behind the flag. First only `loadtest` jobs (`X-Environment: loadtest`) go through Cloud Tasks (`TRANSFORM_CLOUD_TASKS_ENVIRONMENTS=loadtest`), players stay on `inline` until the switch to `cloud-tasks`.

**Clarifications:**

*Round 1 (2026-11-03)*
- Q: Would Provisioned Throughput or AI Studio help, and what would it cost? → A: Researched; both rejected for now.
- Q: Priorities? → A: Yes — paid missions first; also allow transformed photos to arrive later.
- Q: `global` endpoint? → A: To be experimented with; with `gemini-3.1-flash-lite-image` it is the only option.

*Round 2 (2026-11-09)*
- Q: Is `global` acceptable? → A: Yes; prod already uses `us-central1` and OpenAI for validation, so EU-only processing is not a property of the system today.
- Q: Move transformations to a serverless function? → A: No; the transformation stays in the backend, Cloud Tasks only dispatches HTTP requests to it.
- Q: How does it behave with several Cloud Run instances? → A: The limit belongs to the queue, not the instance; see `migration-analysis.md` §5.
- Q: Extra cost? → A: Cloud Tasks within free tier; Cloud Run request time below ~$1/month at ~1,000 transformations.
- Q: Delivery? → A: Iterative stages, each tested on the other machine / in the cloud and deployed to prod before the next (§7).
- Q6: Is `transformationProcessor.js` dead code? → A: Not imported anywhere in `src/`; deleted in stage 1.

---

## 5. Decisions Needed

| ID | Decision | Needed before |
|----|----------|---------------|
| D1 | New dependency `@google/genai` — **approved 2026-11-09** (`^3` after stage 0b; `^2.32.0` if stage 1 ships before Node 24) | Stage 1 |
| D2 | Add `TRANSFORM_MODEL`, `TRANSFORM_LOCATION` (later `TRANSFORM_DISPATCH`, queue settings) to `deploy-prod.yml`. Needed because `--set-env-vars` there replaces all variables, so a value set in the Cloud Run console is lost on the next GitHub deploy. Values come from GitHub repository variables with today's behaviour as default — **approved 2026-11-09** | Stage 1 |
| D3 | New dependencies `@google-cloud/tasks` and `google-auth-library` (OIDC verification) — **approved 2026-11-10** | Stage 2 |
| D4 | Schema change: `transformation_claimed_at TIMESTAMPTZ`, new status value `processing`, index `25` extended to `processing` (migration `29`) — **approved 2026-11-10** | Stage 2 |
| D5 | `geminiValidator.js` (old SDK, retired default models, unused in prod): migrate or delete? Blocks removing `@google-cloud/vertexai` | Stage 3 |
| D6 | Jest job in GitHub Actions so tests run in the cloud (optional stage 0) | Stage 0 |
| D8 | Backend on Node 24 (stage 0b) — **approved 2026-11-09** | Stage 0b |
| D7 | Schema change linking a job to mission / paid flag (depends on Q2) | Stage 4 |

## 6. Definition of Done

- All stages delivered and deployed to prod; FR-001 to FR-010 verified
- TC-1 to TC-16 pass (TC-9 judged by the user)
- Edge cases handled as described
- Unit and integration tests run offline on the development machine; e2e and anything touching the backend or GCP run by the user on the other machine or in CI
- `.ai_project_memory/architecture.md` and `city-alert-backend/docs/photo-validation-api.md` updated (model, endpoint, dispatch)
- `gemini-2.5-flash-image` no longer used in prod before 2027-03-15

---

## 7. Delivery Stages

Rules for every stage:
- Code and tests are written on the development machine. Only unit and integration tests without outside calls run there (FC-2).
- Tests, experiment and infrastructure scripts run on the other machine or in Cloud Shell.
- The stage is deployed with defaults equal to the previous behaviour, then switched by environment variable, then observed in prod before the next stage starts.
- Each stage is one small, self-contained change set (transfer via `city-alert-tools/git-transfer.js`).

### Stage 0 (optional) — Tests in CI

- **Goal:** unit and integration tests run in GitHub Actions on every push, so results do not depend on one machine.
- **Scope:** Jest job (with a Postgres service container for integration tests) in `city-alert-backend/.github/workflows/`; deploy only after it passes. Decision D6.
- **Done:** the job runs green on the current code.

### Stage 0b — Backend on Node 24

- **State:** deployed to prod 2026-11-09 (commit `a976067`); GitHub Actions tests green, prod works. Observing logs for a few days.

- **Goal:** the backend runs on a supported Node version (Node 20 end of life 2026-04-30), so that stage 1 can use `@google/genai` `^3` (needs Node ≥ 22).
- **Analysis:** `migration-analysis.md` §10 (compatibility of dependencies and source checked; complexity LOW).
- **Scope:** `city-alert-backend` only. Other repos use Node only for builds; their CI upgrade is a separate backlog item (`specs/overal_backlog.md`).
- **Code:** `Dockerfile` `FROM node:24-alpine`; `deploy-prod.yml` `node-version: '24'`; `package.json` `"engines": { "node": ">=24" }`; `README.md` prerequisites; `constitution-backend.md`.
- **Tests:** existing unit and integration tests (offline here, on Node 25 locally; on Node 24 on the other machine / CI). No new tests: no behaviour change.
- **Verification (other machine / cloud):** `npm ci`, `npm run typecheck`, `npm test` on Node 24; Cloud Build image build; workflow `/health` check; prod smoke — login, game start, photo validation, one transformation, Montonio / Paysera webhook in logs, workspace login (bcrypt).
- **Rollback:** route Cloud Run traffic to the previous revision, then revert the commit.
- **Done:** prod on Node 24 for a few days without new errors in logs (a one-time `DEP0040` `punycode` warning from `node-fetch` is expected).
- **If delayed:** stage 1 does not wait; it ships with `@google/genai` `^2.32.0` and the bump to `^3` follows after this stage.

### Stage 1 — Model migration (deadline 2027-03-15)

- **Goal:** prod transforms with `gemini-3.1-flash-lite-image` on `global`; cost stored correctly.
- **Plan / runbook:** `plan-stage-1.md`, `quickstart-stage-1.md`.
- **Scope:** FR-001, FR-006, FR-008; TC-8, TC-9, TC-12, TC-13, TC-14.
- **Code:**
  - `validationProcessor.js#transformImage()` on `@google/genai` (`vertexai: true`, `TRANSFORM_LOCATION`), model from `TRANSFORM_MODEL`; defaults `gemini-2.5-flash-image` and the current `VERTEX_AI_LOCATION || 'us-central1'`.
  - Price table per model ID for `transformationUsage.cost`.
  - Delete `src/services/transformationProcessor.js`.
  - `scripts/experiment-image-models.js` for Cloud Shell: reads sample photos and prompts, runs both models at 1/3/5/10 parallel calls, writes images and a results table (latency, 429 count, error text, token usage) to the git-ignored `scripts/results/` folder in Cloud Shell.
  - `deploy-prod.yml`: pass `TRANSFORM_MODEL`, `TRANSFORM_LOCATION` (D2).
  - Semaphore and current retry unchanged; `VERTEX_AI_MAX_CONCURRENT` may be raised from the experiment results.
- **Tests (written and run offline here):** unit tests with mocked `@google/genai` — defaults, env override, response parsing, no-image-part error, 429 detection with the new SDK error shape, cost per model.
- **Verification (other machine / Cloud Shell):** experiment run; user compares images (TC-9).
- **First observation (2026-11-09, local run on the other machine):** `gemini-3.1-flash-lite-image` on `global` works and is fast (~7 s per image), but the images look somewhat more primitive than `gemini-2.5-flash-image`. TC-9 not yet accepted; next compare with `gemini-3.1-flash-image` (non-lite, ~$0.067 [UNVERIFIED]) on the same photos and prompts. **Decision 2026-11-09:** `gemini-3.1-flash-image` on `global` accepted (TC-9, ~10 s per image, quality sufficient); it becomes the prod target instead of Lite. Price row added from third-party sources (input 0.50 / text 3.00 / image 60.00 per 1M) — confirm on the official page. Ideas for later: Lite as fallback model on 429 (stage 1–2), Lite for free missions (stage 4). **Decision 2026-11-09 (later):** `gemini-3.1-flash-image` / `global` is the code default; rollback = repository variables `TRANSFORM_MODEL=gemini-2.5-flash-image`, `TRANSFORM_LOCATION=us-central1`. This replaces NFR-004 / TC-12 "defaults reproduce today" for stage 1. `VERTEX_AI_LOCATION` is no longer a fallback for the transformation location.
- **Prod rollout:**
  1. Deploy with defaults → existing missions transform as before (TC-12).
  2. Set `TRANSFORM_MODEL=gemini-3.1-flash-lite-image`, `TRANSFORM_LOCATION=global` → watch logs, workspace transformation view, stored cost.
- **Rollback:** revert the two variables.
- **429 in prod (2026-11-10, `prod.log`):** load test with `VERTEX_AI_MAX_CONCURRENT=3`, 6 jobs: 3 failed with 429 after both attempts; one-by-one run: 2 of 6 failed. The project quota (`gemini-3.1-flash-image_default_res`, global) showed 0 % use and a single call still got 429 — Google's shared capacity for the model, not our concurrency or quota. Local runs an hour earlier (5 in parallel) had none. `gemini-2.5-flash-image` is deprecated, so it is not used as fallback.
- **Fix (2026-11-10, deployed):** second attempt after a 429 goes to `TRANSFORM_FALLBACK_MODEL` (default `gemini-3.1-flash-lite-image`, same location) without the 30 s cooldown; `none` disables. 429 log line carries `error.details` (project quota vs shared capacity); client log line carries `project=`. Open: whether lite also gets 429 at the same moments — watch `↪️ Retrying job … with fallback model` followed by failures.
- **Priority PayGo trial (2026-11-11, local, `eu`, dropped):** a 429 opened a 60 s window in which calls carried the Priority PayGo headers. `images5.log`: the one retry was served as `ON_DEMAND_PRIORITY` and succeeded. `images6.log`: after 2 standard successes all 8 priority calls got 429 within 2.5 s ("Resource has been exhausted (e.g. check quota)"), 4 of 6 jobs failed — priority does not avoid these 429s, and retrying with no pause burned every attempt. Code discarded.
- **Target chain (2026-11-11, deployed 2026-11-12):** `TRANSFORM_TARGETS` (`model@location`, `;`-separated) replaces `TRANSFORM_MODEL` / `TRANSFORM_LOCATION` / `TRANSFORM_FALLBACK_*`. Default: `gemini-3.1-flash-image` on `global` → `us` → `eu`, then `gemini-3.1-flash-lite-image@global` (lite is served on `global` only per the model page, so no lite `eu` / `us`). A target that returns 429 or 404 is blocked for 60 s per process and the job tries the next free one at once; all blocked → wait until one is free (≤ 30 s at a time), start again from the first; after 3 min of waiting the transformation is `failed`. A timeout is retried once on the same target. `result_json.transformationAttempts` lists every call (`model`, `location`, `at`, `outcome`), also on failure; the load test writes it to the `attempts` column. No DB change. First local run with the chain (`images7.log`, 2 × 6 jobs, semaphore 1): 12/12 completed — 4 on `global`, 6 on `us`, 2 on lite, one 29 s pause; `eu` got 429 every time, each right after a `global` 429. So `us` comes before `eu` in the default (one run only; `eu` may share the `global` limit).
- **First prod run with the chain (2026-11-12, `images8.log`, 6 jobs at once, semaphore 1):** 5 of 6 transformed within 83 s of the commits (model calls 10–18 s). Of 7 calls one got 429, on `global`; that job moved to `us` at once and succeeded, with no pause. The one failure was not a 429: the model answered in 2 s with text only ("Here is your semi-cartoon illustration…", `finishReason=STOP`, no image), while the same task and prompt worked in another slot. That was random model behaviour; the Vertex docs mention requests that "return only text". **Decision 2026-11-12:** send `responseModalities: ['IMAGE']` instead of `['TEXT', 'IMAGE']`, so a text-only answer can't happen (tested locally on the other machine: works). No retry for a response without an image: one case in all runs, and that case can no longer occur. Add a retry once only if `No candidates` / `No parts` / `No image data` errors show up in prod.
- **Open items (2026-11-13):**
  - Deploy `responseModalities: ['IMAGE']` (code, unit test, `docs/photo-validation-api.md`). Next prod load test: no `400` / `INVALID_ARGUMENT`, and `gemini-3.1-flash-lite-image@global` still returns images.
  - Watch prod logs for `No candidates` / `No parts` / `No image data in transformation response`. If they recur, add one retry: at once, without blocking the target (not a capacity problem), like the timeout retry.
  - Watch `⏸️ All … transformation targets rate limited` and `failed` transformations until ~2026-11-16 (stage 1 "Done").
  - Remove the GitHub repository variables `TRANSFORM_MODEL`, `TRANSFORM_LOCATION`, `TRANSFORM_FALLBACK_MODEL`, `TRANSFORM_FALLBACK_LOCATION` if still set; they are no longer read.
  - Stored cost on `us` / `eu` is slightly low: the price table has the `global` image output rate (60 per 1M); non-global is reported as 66 [UNVERIFIED].
  - Known limits until stage 2: Cloud Run throttles CPU outside requests, so a pause can last longer than planned; transformations waiting in memory are lost on scale-down or deploy (transformation stays `pending`).
- **Done:** prod on the new model for at least one week without increased `failed` transformations.

### Stage 2 — Cloud Tasks dispatch (single queue)

- **Baseline before stage 2 (added 2026-11-09):** `city-alert-backend/scripts/load-test-transformations.js` takes a city-alert-manager fixture (`tasks/test_<mission>.json`), prompts from the local `city-alert-data` mission and the fixture photos, and starts N validation + transformation jobs at once through the public API (init → upload → commit → poll) and records validation / transformation time per job, failures and cost (`X-Environment: loadtest`). Run on the other machine against the local backend with `VERTEX_AI_MAX_CONCURRENT=1` and `=4` to measure the semaphore queue and whether `gemini-3.1-flash-image` on `global` returns 429 for parallel calls. Results set the queue's `maxConcurrentDispatches`. The same script is the tool for TC-6 / TC-7 later.
- **Baseline result 2026-11-09 (local backend, `VERTEX_AI_MAX_CONCURRENT=5`, 6 jobs at once, `gemini-3.1-flash-image` / `global`; `images.log`):** 5 transformations ran in parallel, **no 429**, each 8.5–9.9 s; the 6th waited in the semaphore (`position 1, 5 active`) and finished after 17 s. The `gen-lang-client-…` project used locally is the prod project, so the result holds for prod. Follow-up: `VERTEX_AI_MAX_CONCURRENT` added to `deploy-prod.yml` (GitHub variable, default 3 per instance; max 2 instances → up to 6 in parallel) until stage 2 replaces the semaphore.

- **Goal:** transformations run as HTTP requests dispatched by Cloud Tasks; global limit across instances; nothing lost on deploy.
- **Scope:** FR-004, FR-005, FR-007, FR-009, FR-010; NFR-002, NFR-003; TC-5, TC-6, TC-7, TC-10, TC-11, TC-15, TC-16. Decisions D3, D4.
- **Code:**
  - Migration `29`: `transformation_claimed_at`, status `processing`, index update.
  - `POST /internal/transform/:jobId`: OIDC check, atomic claim (`pending`, or `processing` with an expired claim → `processing`), fresh signed URL, `transformImage()`, save result. Returns 2xx for done / already done / non-retryable, 5xx or 429 for retryable errors; marks `failed` when the task's retry count reaches the last attempt.
  - In `validationProcessor.js`, `TRANSFORM_DISPATCH=cloud-tasks` creates a task instead of `setImmediate()`; `inline` keeps today's path.
  - Workspace backend (`workspaceService.js#getTransformationQueueStatus`) and `city-alert-workspace` `Transformations.tsx`: `processing` status; "stuck" from `transformation_claimed_at` / `updated_at` instead of the in-memory snapshot (workspace checked with `tsc` only, never run).
  - `scripts/setup-transform-queue.sh` for Cloud Shell, idempotent: queue in `europe-central2` (`maxConcurrentDispatches`, `maxDispatchesPerSecond`, `maxAttempts`, `minBackoff`, `maxBackoff`), invoker service account with `run.invoker`, enqueuer rights for the backend service account.
  - `deploy-prod.yml`: `TRANSFORM_DISPATCH`, queue name, invoker service account, backend URL (audience).
- **Tests (written and run offline here):** unit — claim logic, idempotency, OIDC rejection, status codes per error type, dispatch switch; integration — endpoint with test DB and mocked model.
- **Verification (Cloud Shell, Q7 decides environment):**
  1. Set `--min-instances 2` temporarily.
  2. Submit 10+ validations with transformation in parallel (script); check logs: requests on more than one instance, never more than N concurrent model calls, all `completed` (TC-6).
  3. Redeploy during a run → all end `completed` / `failed` (TC-7).
  4. Force a task re-run in Cloud Tasks for a completed job → no second model call (TC-10).
  5. Call the endpoint without a token → 401/403 (TC-11).
- **Prod rollout:** deploy with `TRANSFORM_DISPATCH=inline` → run setup script → switch to `cloud-tasks` → observe.
- **Rollback:** `TRANSFORM_DISPATCH=inline`.
- **Done:** one week in prod on `cloud-tasks` without stuck or lost transformations.

### Stage 3 — Cleanup

- **Goal:** one code path.
- **Scope:** remove the inline path, `TransformationSemaphore`, `transformImageWithSemaphore`, `getTransformationQueueSnapshot` and `TRANSFORM_DISPATCH`; resolve D5 and remove `@google-cloud/vertexai` if possible; update `architecture.md` and `photo-validation-api.md`.
- **Done:** tests green, no reference to the removed code.

### Stage 4 — Priorities

- **Goal:** paid and needed-now transformations get reserved capacity.
- **Scope:** FR-002, FR-003; TC-1 to TC-4. Needs Q1, Q2, D7.
- **Code:** second queue (`transform-high` / `transform-low`), backend decision of the queue per job, setup script and env for both queues.
- **Done:** queue choice verified on paid and free missions in prod.

### Later (not planned)

- Flex PayGo for the low queue (Q5).
- Separate Cloud Run service for transformations if they start to affect API latency — only the queue target URL changes.

---

## 10. Integration Context

**External Systems:**
- **Vertex AI (Gemini image models):** image transformation
  - **Business purpose:** stylised version of the player's photo shown later in the mission
  - **Data exchange:** prompt + JPEG inline (base64) in, image part out
  - **Timing:** after validation; eventually consistent `transformedUrl`
- **Cloud Tasks (from stage 2):** queue in `europe-central2`; HTTP push with OIDC token to the backend; payload is only the job ID
- **Google Cloud Storage:** original download (fresh signed URL per attempt) and result upload
- **City Mission app (city-alert):** reads `transformedUrl` via `useTransformedImageFetch` / polling (unchanged)
- **Workspace (city-alert-workspace):** transformation view reads `jobs` via `/v1/workspace/transformations`

**Integration Constraints:**
- Standard PayGo: no fixed quota, 429 on contention, organization spend tiers on the `global` endpoint.
- `gemini-3.1-flash-lite-image`: `global` only, 1K output, launch stage not stated.
- Cloud Tasks delivers at least once; the endpoint must be idempotent.
- Cloud Run request timeout 300 s (`deploy-prod.yml`).

---

## 11. Feature-Specific Constraints

**FC-1:** Retirement deadline
- **Description:** `gemini-2.5-flash-image` is retired on 2027-03-15.
- **Impact:** stage 1 must be live in prod before that date, independent of the other stages.

**FC-2:** No calls to the backend from the development machine (main rule)
- **Description:** from the development machine nothing calls the City Alert backend (any environment) or GCP (Vertex, GCS, Cloud Tasks, gcloud), and nothing is run, tested or deployed there. Everything is verified on another machine or in GCP.
- **Impact:** safe defaults and env switches in every stage (NFR-004); experiment, load test and infrastructure as scripts for Cloud Shell. Unit and integration tests without outside calls (SDKs mocked, outbound network blocked, Postgres only on loopback) may run on the development machine; everything that needs the backend or GCP runs elsewhere.

**FC-3:** `deploy-prod.yml` replaces environment variables
- **Description:** `--set-env-vars` overwrites all variables on each GitHub deploy.
- **Impact:** every new switch must be added to the workflow (D2), otherwise a console change is lost on the next deploy.

### Feature-Specific Assumptions

**FA-1:** The failing second call is a 429 from DSQ contention — validated by TC-14.

**FA-2:** 1K output is enough — the frontend already resizes to 1024 px (`validationProcessor.js:229-236`).

**FA-3:** `gemini-2.5-flash-image` works through `@google/genai` on Vertex, so stage 1 can ship with the old model as default — validated by TC-12.

---

## 12. References

**Project Context:**
- Constitution: `.ai_project_memory/constitution.md`
- Architecture: `.ai_project_memory/architecture.md`
- Research: `research.md`, `migration-analysis.md` (same folder)

**Code:**
- `city-alert-backend/src/services/validationProcessor.js` – model call, semaphore, retry, cost, background start (`:443`)
- `city-alert-backend/src/services/workspaceService.js#getTransformationQueueStatus()`, `src/routes/workspaceRoutes.js:711` – queue view
- `city-alert-backend/.github/workflows/deploy-prod.yml` – Cloud Run deploy and env vars
- `city-alert-backend/docker/postgres-init/18-immediate-validation-response.sql`, `25-transformation-queue-index.sql` – `transformation_status`
- `city-alert-workspace/src/pages/Transformations.tsx`, `src/lib/api.ts:684` – status badges and type
- `city-alert/hooks/useTransformedImageFetch.ts` – late fetch of transformed images

**External References:** see `research.md` §8 and `migration-analysis.md` §9.
