# Implementation Plan: 009 Stage 2 — Cloud Tasks Dispatch (single queue)

**Branch**: `009-image-transformation-scaling` | **Date**: 2026-11-10 | **Spec**: `spec.md` §7 Stage 2
**Input**: `spec.md`, `research.md` §10 (Cloud Tasks findings), `migration-analysis.md`, stage 1 code in prod
**Decisions**: D3 (`@google-cloud/tasks`, `google-auth-library`) and D4 (migration `29`) approved 2026-11-10. Canary: only `loadtest` jobs use Cloud Tasks first (Q7). Queue: 4 concurrent, backoff 10–300 s; at most **one retry** (2 model attempts) — a missing transformation is acceptable (user, 2026-11-10).
**Prerequisite**: stage 1 in prod (done 2026-11-09); 011 backlog 5b (daily limits) in the same or an earlier deploy.

## Summary

Background transformations stop running in-process (`setImmediate` + per-instance semaphore). When the dispatch flag selects Cloud Tasks for a job, the backend creates one Cloud Tasks HTTP task per job; Cloud Tasks calls a new internal endpoint `POST /internal/transform/:jobId` on the same Cloud Run service with an OIDC token. The endpoint claims the job atomically in Postgres, runs the existing transformation steps (download → model → JPEG → GCS → signed URL), saves the result, and answers with a status code that tells Cloud Tasks whether to retry. The queue's `max-concurrent-dispatches` is the one global limit across instances, and queued work survives deploys.

Rollout is a canary: `TRANSFORM_DISPATCH=inline` (default) plus `TRANSFORM_CLOUD_TASKS_ENVIRONMENTS=loadtest` sends only load-test jobs through Cloud Tasks in prod; players stay on today's path until `TRANSFORM_DISPATCH=cloud-tasks`.

Not in this stage: removing the inline path / semaphore (stage 3), priorities and a second queue (stage 4), the legacy synchronous mode (`immediate_validation_response=false`, used by city-alert-manager) — it stays inline.

## Implementation Conflicts

**Status**: No Conflicts Found

Checked 2026-11-10 against `specs/*/plan*.md`, `specs/*/tasks*.md`: no other spec touches `validationProcessor.js`, `jobService.ts` claim logic, `/internal/*` routes, `workspaceService.js#getTransformationQueueStatus` or migration numbers ≥ 29. 011 backlog 5b (`dailyUsageLimits.ts`) is called in `processValidationJob` **before** dispatch, so it applies to both paths without change; this plan keeps that call site.

---

## Technical Context

**Language/Version**: Node.js 24, TypeScript 5.9 / JavaScript (ESM, NodeNext). New modules in TypeScript.
**Primary Dependencies**: `@google-cloud/tasks` ^7.3.1 (new), `google-auth-library` ^10.9.1 (new direct; dedupes with `@google/genai`'s copy — research §10.1), `@google/genai` ^3 (stage 1), Sharp, `@google-cloud/storage`
**Storage**: PostgreSQL 15 (Cloud SQL). Migration `29`: `jobs.transformation_claimed_at TIMESTAMPTZ`, status value `processing`, queue index extended
**Testing**: Jest 30 (ESM, `jest.unstable_mockModule`); unit tests offline; one integration test for the claim SQL against a loopback Postgres only (skipped otherwise)
**Target Platform**: Cloud Run `europe-central2` (`--allow-unauthenticated`, `--timeout 300`, 1–2 instances), Cloud Tasks queue in `europe-central2`
**Project Type**: single backend service + small workspace (admin UI) type change
**Performance Goals**: up to 4 transformations at once globally (~10 s each, measured 2026-11-09); no added latency for validation
**Constraints**: FC-2 (nothing from the development machine touches backend / GCP; infra via Cloud Shell script); `deploy-prod.yml` replaces env vars on each deploy (FC-3); old app builds must not notice (API unchanged); NFR-003 timeouts 240 s < 270 s < 300 s
**Scale/Scope**: ~10 teams / day today, a ~30-team event possible later (Q4)

## Constitution Check

**Applicable Constitution**: backend + core
**Source Documents**: `../../.ai_project_memory/constitution.md`, `../../.ai_project_memory/constitution-backend.md`, `../../.ai/0_core_memory/coding-standards.md`

### Compliance Checklist

- [x] **Core 1.1 SRP**: dispatch decision + enqueue (`transformationDispatch.ts`), OIDC check (`middleware/cloudTasksAuth.ts`), task handler (`internalTransformController.ts`), claim SQL (`jobService.ts`); `validationProcessor.js` keeps orchestration
- [x] **Core 1.3 No silent failures**: enqueue failure → logged and falls back to inline (job is never left `pending` without a worker); every non-2xx / give-up path logs job ID, attempt and reason
- [x] **Core 2 Security**: endpoint accepts only a Google-signed OIDC token with the configured audience and service-account email (FR-009); no secrets in code; invoker SA and URL from env
- [x] **Core 3 Git**: user commits; no `--no-verify`
- [x] **Coding standards "one shared implementation"**: inline and Cloud Tasks paths share `transformImage()` and one `saveTransformationResult()`; no copy of the model call
- [x] **Coding standards Testing**: unit (dispatch, auth, handler status matrix, claim SQL, workspace stuck logic), integration (claim semantics on real Postgres, loopback only), e2e (prod canary with the load-test script, quickstart)
- [x] **Backend IX "hard-coded limits → env"**: lease, attempts, deadline, queue name, environments list from env
- [x] **CLAUDE.md "Ask first"**: new dependencies (D3) and schema change (D4) approved 2026-11-10
- [x] **Backend "no migration tool"**: sequential SQL file `29-…sql`, additive (old code keeps working)

**Violations Found**: none
**Remediation**: n/a

## Project Structure

### Documentation (this feature)
```
specs/009-image-transformation-scaling/
├── spec.md                  # Stage 2 scope §7, decisions §5, Q4 / Q7 answered
├── research.md              # §10 Cloud Tasks findings (new)
├── plan-stage-2.md          # This file (data model and contract inline, §2–§3)
├── quickstart-stage-2.md    # Infra setup, canary, verification, switch, rollback
└── tasks-stage-2.md         # Next: /n-107-tasks
```

### Source Code (`city-alert-backend/`)
```
docker/postgres-init/
└── 29-transformation-claim.sql          # NEW — claimed_at column, index for 'processing'
src/services/
├── transformationDispatch.ts            # NEW — config, shouldUseCloudTasks(), enqueueTransformation()
├── jobService.ts                        # MODIFIED — claimTransformation(), releaseTransformation(), finishTransformation helpers
├── validationProcessor.js               # MODIFIED — dispatch switch; export transformImage(), saveTransformationResult()
└── workspaceService.js                  # MODIFIED — 'processing' in queue view; stuck from DB timestamps
src/middleware/
└── cloudTasksAuth.ts                    # NEW — OIDC verification (google-auth-library)
src/controllers/
└── internalTransformController.ts       # NEW — POST /internal/transform/:jobId
src/routes/
└── internalRoutes.ts                    # NEW — mounted at /internal (no API key; OIDC only)
src/server.js                            # MODIFIED — mount /internal
scripts/
└── setup-transform-queue.sh             # NEW — Cloud Shell, idempotent: API, queue, invoker SA, IAM
.github/workflows/deploy-prod.yml        # MODIFIED — dispatch flag, env list, queue, invoker SA, target URL
docs/photo-validation-api.md             # MODIFIED — processing status, dispatch, internal endpoint
__tests__/unit/services/transformationDispatch.test.ts      # NEW
__tests__/unit/middleware/cloudTasksAuth.test.ts            # NEW
__tests__/unit/controllers/internalTransform.test.js        # NEW
__tests__/unit/services/validationProcessor.test.js         # MODIFIED — dispatch switch cases
__tests__/unit/services/transformationClaimSql.test.js      # NEW — SQL text / params of claim helpers
__tests__/unit/services/workspaceTransformationQueue.test.js # NEW — stuck / processing logic
__tests__/integration/db/transformationClaim.test.js        # NEW — loopback Postgres only
city-alert-workspace/src/lib/api.ts, src/pages/Transformations.tsx  # MODIFIED — 'processing' status (tsc only)
```

**Structure Decision**: same backend service handles the task (spec D-runtime, migration-analysis §5); no new Cloud Run service.

---

## Phase 0: Research (done)

`research.md` §10: versions (§10.1), `europe-central2` supported (§10.2), headers / OIDC / deadline / IAM (§10.3), queue fields (§10.4), task-name dedup 24 h (§10.5), **two retry budgets** (§10.6), local-test limits (§10.7). No open NEEDS CLARIFICATION.

## Phase 1: Design

### 1. Dispatch decision and enqueue — `src/services/transformationDispatch.ts`

`getDispatchConfig(env = process.env)`:

| Field | Env | Default |
|-------|-----|---------|
| `mode` | `TRANSFORM_DISPATCH` | `inline` (`inline` \| `cloud-tasks`; anything else → `inline` + warn) |
| `cloudTasksEnvironments` | `TRANSFORM_CLOUD_TASKS_ENVIRONMENTS` | `[]` (list separated by `;` or `,`, trimmed, lower-case; use `;` in GitHub because `--set-env-vars` splits on commas) |
| `project` | `GOOGLE_CLOUD_PROJECT_ID` | — |
| `location` | `TRANSFORM_TASKS_LOCATION` | `europe-central2` |
| `queue` | `TRANSFORM_TASKS_QUEUE` | `image-transform` |
| `invokerServiceAccount` | `TRANSFORM_INVOKER_SA` | — |
| `targetBaseUrl` | `TRANSFORM_TARGET_URL` | — (also the OIDC audience) |
| `dispatchDeadlineSeconds` | `TRANSFORM_DISPATCH_DEADLINE_SECONDS` | `270` |
| `maxModelAttempts` | `TRANSFORM_MAX_ATTEMPTS` | `2` (one retry) |
| `claimLeaseSeconds` | `TRANSFORM_CLAIM_LEASE_SECONDS` | `300` |

`shouldUseCloudTasks(job, config)` → `true` when the job is in immediate mode and (`mode === 'cloud-tasks'` **or** `job.environment` is in `cloudTasksEnvironments`) **and** the Cloud Tasks settings are complete (`project`, `invokerServiceAccount`, `targetBaseUrl`); incomplete settings → `false` + one warning per process (so a half-configured deploy keeps working inline).

`enqueueTransformation(jobId, config)` — lazily created `CloudTasksClient`:
```js
client.createTask({
  parent: client.queuePath(project, location, queue),
  task: {
    name: client.taskPath(project, location, queue, `transform-${jobId}`),
    dispatchDeadline: { seconds: dispatchDeadlineSeconds },
    httpRequest: {
      httpMethod: 'POST',
      url: `${targetBaseUrl}/internal/transform/${encodeURIComponent(jobId)}`,
      oidcToken: { serviceAccountEmail: invokerServiceAccount, audience: targetBaseUrl },
    },
  },
});
```
`ALREADY_EXISTS` (gRPC code 6) → treated as success (dedup, research §10.5). Other errors are thrown.

### 2. Data model — migration `docker/postgres-init/29-transformation-claim.sql`

```sql
ALTER TABLE jobs ADD COLUMN IF NOT EXISTS transformation_claimed_at TIMESTAMPTZ DEFAULT NULL;
COMMENT ON COLUMN jobs.transformation_claimed_at IS
  'Set when a Cloud Tasks worker claims the transformation (status processing); lease for takeover (spec 009 stage 2)';

-- Queue view now lists processing jobs as well (index 25 covered pending/failed only)
DROP INDEX IF EXISTS idx_jobs_transformation_queue;
CREATE INDEX IF NOT EXISTS idx_jobs_transformation_queue
  ON jobs(updated_at DESC)
  WHERE transformation_status IN ('pending', 'processing', 'failed');
```
`transformation_status` is `TEXT` without a CHECK, so `processing` needs no constraint change. Additive: today's code ignores the column and the new value.

**State transitions** (`transformation_status`, immediate mode):

```
NULL ──(validation passed, prompt, under daily limit)──► pending
NULL ──(over daily limit, 011-5b)──────────────────────► skipped
pending ──(inline: background run)──────────────────────► completed | failed          (unchanged)
pending ──(cloud-tasks: claim)──────────────────────────► processing
processing ──(model ok, saved)──────────────────────────► completed
processing ──(retryable error, attempt 1)───────────────► pending      (released, task retried once)
processing ──(retryable on attempt 2 / non-retryable)───► failed
processing ──(instance SIGTERM, e.g. deploy)────────────► pending      (released by the stopping instance)
processing ──(lease expired, next delivery)─────────────► processing   (taken over, TC-15)
processing ──(instance crash, no delivery left)─────────► stays processing → workspace "stuck" (accepted: no transformation)
```

**Claim helpers** in `src/services/jobService.ts` (all single statements, so atomic):

| Function | SQL (essence) | Returns |
|----------|---------------|---------|
| `claimTransformation(jobId, leaseSeconds)` | `UPDATE jobs SET transformation_status='processing', transformation_claimed_at=NOW(), updated_at=$now WHERE id=$1 AND (transformation_status='pending' OR (transformation_status='processing' AND transformation_claimed_at < NOW() - make_interval(secs => $2))) RETURNING *` | job row or `null` |
| `releaseTransformation(jobId)` | `… SET transformation_status='pending', transformation_claimed_at=NULL … WHERE id=$1 AND transformation_status='processing'` | — |
| `failTransformation(jobId, message)` | `… SET transformation_status='failed', transformation_claimed_at=NULL, error_json=… WHERE id=$1 AND transformation_status='processing'` | — |

`saveTransformationResult(jobId, transformedUrl, usage)` (moved out of `runBackgroundTransformation`, shared by both paths): re-read `result_json`, merge `transformedUrl` / `transformationUsage`, set `transformed_url`, `transformation_status='completed'`, `transformation_claimed_at=NULL`.

### 3. Contract — `POST /internal/transform/:jobId`

- Mounted at `/internal` in `server.js` **without** `validateApiKey`; `cloudTasksAuth` middleware first.
- **Auth** (`src/middleware/cloudTasksAuth.ts`): `Authorization: Bearer <id token>` → `OAuth2Client.verifyIdToken({ idToken, audience: TRANSFORM_TARGET_URL })`; require `payload.email === TRANSFORM_INVOKER_SA` and `payload.email_verified === true`. Missing / malformed header or failed verification → **401**; valid Google token for another account → **403**; endpoint not configured (`TRANSFORM_INVOKER_SA` or `TRANSFORM_TARGET_URL` unset) → **404** (endpoint effectively off). Each rejection logged at WARN without the token.
- Request body: none. Headers read: `X-CloudTasks-TaskRetryCount` (attempt = value + 1).

| Situation | Action | Response |
|-----------|--------|----------|
| Job not found | log WARN | **200** (drop task) |
| `transformation_status` is `completed`, `failed`, `skipped` or `NULL` | nothing (TC-10 completed case) | **200** |
| `processing` with a valid lease (another worker running) | nothing | **503** (retry later; a 2xx would delete the task while the other worker may still die). On the queue's last attempt: **200** + WARN, job left to the running worker |
| claim succeeded | fresh signed URL for the original (60 min) → `transformImage()` → `saveTransformationResult()` | **200** |
| retryable error (`isRateLimitError` / `isTimeoutError`) and attempt < `TRANSFORM_MAX_ATTEMPTS` | `releaseTransformation()` → `pending` (TC-5) | **503** |
| retryable error on attempt ≥ `TRANSFORM_MAX_ATTEMPTS`, or non-retryable error | `failTransformation()` with structured log (same fields as today's background log) | **200** |
| unexpected error before / around the claim (DB down) | log ERROR | **500** (retry) |

- No semaphore on this path: the queue limits concurrency.
- **Graceful shutdown**: the process keeps the IDs it has claimed; on `SIGTERM` (Cloud Run gives ~10 s before stopping, e.g. during a deploy) it calls `releaseTransformation()` for each, so the interrupted task's next delivery claims the job at once instead of waiting for the 300 s lease. A crash without `SIGTERM` leaves the job `processing`; the workspace marks it stuck (accepted, no transformation).
- Body of 2xx / 503: `{ "ok": true|false, "status": "<outcome>" }` for logs only.

**Queue** (created by the setup script, research §10.4, §10.6):

| Setting | Value | Why |
|---------|-------|-----|
| `max-concurrent-dispatches` | 4 | user decision (Q4); 5 parallel measured without 429 |
| `max-dispatches-per-second` | 1 | smoothing (NFR-002); 4 × ~10 s needs < 1/s |
| `max-attempts` | 3 | 2 model attempts + 1 spare delivery for a deploy-interrupted attempt (research §10.6) |
| `min-backoff` / `max-backoff` | 10 s / 300 s | user decision |
| `max-doublings` | 5 | with 3 attempts only the first waits matter (10 s, 20 s) |

Timeouts (NFR-003): model 240 s < dispatch deadline 270 s < Cloud Run request timeout 300 s ≤ claim lease 300 s.

### 4. Changes in `src/services/validationProcessor.js`

In immediate mode, where `setImmediate(runBackgroundTransformation…)` is today:
```js
if (shouldUseCloudTasks(job, dispatchConfig)) {
  try {
    await enqueueTransformation(jobId, dispatchConfig);
    console.log(`📨 Transformation for job ${jobId} queued in Cloud Tasks`);
  } catch (err) {
    console.error(`❌ Cloud Tasks enqueue failed for job ${jobId}, running inline:`, err.message);
    setImmediate(() => runBackgroundTransformation(…));   // never leave the job without a worker
  }
} else {
  setImmediate(() => runBackgroundTransformation(…));     // unchanged (TC-16)
}
```
- The daily-limit check (011-5b) stays before this block → applies to both paths.
- Legacy mode unchanged (synchronous, semaphore).
- `transformImage` and the new `saveTransformationResult` are exported for the controller; `runBackgroundTransformation` uses `saveTransformationResult` too.

### 5. Workspace (FR-007)

- `workspaceService.js#getTransformationQueueStatus` and the detail query: `transformation_status IN ('pending', 'processing', 'failed')`; select `transformation_claimed_at`.
- `orphaned` (field name kept for the UI) computed from the DB instead of the per-process snapshot alone:
  - `processing` and `claimed_at` older than `TRANSFORM_CLAIM_LEASE_SECONDS` → stuck;
  - `pending` and `updated_at` older than 15 min (`TRANSFORM_STUCK_PENDING_SECONDS`, default 900) → stuck;
  - the old snapshot rule is kept only as an extra signal for inline jobs (`pending`, not in this process's queue, nothing active).
- `city-alert-workspace`: `TransformationStatus` gains `'processing'`; a badge for it in `Transformations.tsx`. Checked with `tsc` only (workspace is never run here).

### 6. Infra — `scripts/setup-transform-queue.sh` (Cloud Shell only)

Idempotent (`describe || create`, `update` for settings): enable `cloudtasks.googleapis.com`; create / update queue `image-transform` in `europe-central2` with §3 settings; create service account `transform-invoker`; grant it `roles/run.invoker` on the service; grant the Cloud Run runtime service account (read from `gcloud run services describe`) `roles/cloudtasks.enqueuer` on the queue and `roles/iam.serviceAccountUser` on `transform-invoker`; print the values for the GitHub variables. Header comment: never run on the development machine.

### 7. `deploy-prod.yml`

Step env from repository variables, defaults in the run script:
`TRANSFORM_DISPATCH` (`inline`), `TRANSFORM_CLOUD_TASKS_ENVIRONMENTS` (empty), `TRANSFORM_INVOKER_SA` (empty), `TRANSFORM_TASKS_QUEUE` (`image-transform`); `TRANSFORM_TARGET_URL` = the existing `BACKEND_URL` value. Appended to `--set-env-vars`. With no variables set the deploy behaves as today (endpoint returns 404, everything inline). An empty value (`KEY=`) is valid in `--set-env-vars`; a multi-environment list uses `;` (e.g. `loadtest;stage`), never commas.

### 8. Stack constitution

`constitution-backend.md`: rows for `@google-cloud/tasks` and `google-auth-library`; feature config `TRANSFORM_DISPATCH`, `TRANSFORM_CLOUD_TASKS_ENVIRONMENTS`, queue / invoker / target / lease / attempts; `/internal/*` in the auth model (OIDC only). Updated with this plan.

### Post-design Constitution Check

Unchanged — no violations.

## Phase 2: Task Planning Approach

*Executed by `/n-107-tasks` → `tasks-stage-2.md`.*

- Setup: `npm install @google-cloud/tasks@^7.3.1 google-auth-library@^10.9.1`; migration file.
- Tests first: dispatch config / decision / enqueue shape; auth middleware matrix; handler status matrix (mock `jobService`, `transformImage`, storage); claim SQL text; processor dispatch switch incl. enqueue-failure fallback and legacy mode; workspace stuck logic; integration claim test (loopback guard).
- Then code in dependency order: migration → `jobService` helpers → `transformationDispatch.ts` → `validationProcessor.js` refactor → middleware → controller + route + `server.js` → workspace backend → workspace UI type → setup script → workflow → docs.
- Static checks: `npm run typecheck`, offline `npm test`, workspace `tsc`.
- Hand-offs (user): commit, migration 29 on Cloud SQL, deploy inline, setup script, canary vars, load test (TC-6/7/10/11/15), switch, observe, rollback test (TC-16).

## Dependencies Analysis

### Prerequisites

| Dependency | Source | Status | Notes |
|------------|--------|--------|-------|
| Stage 1 in prod | 009 | Done 2026-11-09 | `imageTransformation.ts`, error classifiers reused |
| Migration 29 applied to Cloud SQL | user | Required before deploy with the new code | additive; old code unaffected |
| Cloud Tasks API, queue, invoker SA, IAM | setup script (Cloud Shell) | Required before canary | idempotent |
| GitHub variables (`TRANSFORM_INVOKER_SA`, env list, …) | repo settings | Required for canary | unset = inline |
| Load-test script | `scripts/load-test-transformations.js` | Done | sends `X-Environment: loadtest` → canary jobs |
| 011-5b daily limits | backend | Implemented, not deployed | same deploy is fine |

### Provides

| Output | Used By | Description |
|--------|---------|-------------|
| Queue + internal endpoint | Stage 3 | inline path and semaphore can be removed |
| `processing` status + claim | Stage 4 | second (priority) queue reuses the endpoint |

---

## Work Streams

- [x] [API] — dispatch, claim, endpoint, auth, processor refactor
- [x] [DB] — migration 29
- [x] [UI] — workspace status type / badge (tsc only)
- [x] [TEST] — unit, loopback integration; e2e by quickstart
- [x] [INFRA] — setup script, workflow, GitHub variables

[DB] before [API] claim code; [TEST] before [API]; [INFRA] script independent; workflow after the env names are final; [UI] after the backend field names.

---

## Complexity Tracking

Not needed — no constitution violations. Complexity: **HIGH** (several modules, external integration, new auth path, schema change).

---

## Use Case Specific NFRs

### Reliability
| Requirement | Target | Measurement |
|-------------|--------|-------------|
| No lost transformation on deploy | 0 jobs left `pending` / `processing` > 15 min after a deploy (crash without `SIGTERM` excepted) | TC-7, workspace stuck flag |
| Global concurrency | ≤ 4 model calls at once across instances | TC-6: Cloud Tasks queue metrics + logs |
| Duplicate delivery | 1 model call per job | TC-10 |

### Security
| Requirement | Target | Measurement |
|-------------|--------|-------------|
| Internal endpoint | only OIDC from `transform-invoker` with the backend audience | TC-11 (no token → 401, other account → 403) |

---

## Acceptance Criteria

*No BRD; criteria trace to `spec.md` FR / NFR / TC and stage-specific IMPL items.*

### Dispatch
- [FR-005] With Cloud Tasks selected, transformations run via the queue; the limit holds across instances; queued work survives deploys (TC-6, TC-7)
- [FR-010] `TRANSFORM_DISPATCH=inline|cloud-tasks`, default `inline` (TC-16)
- [009-S2-IMPL-01] `TRANSFORM_CLOUD_TASKS_ENVIRONMENTS` routes matching job environments to Cloud Tasks while the mode is `inline` (canary)
- [009-S2-IMPL-02] Enqueue failure → inline fallback with an error log; no job stays `pending` without a worker
- [009-S2-IMPL-03] Incomplete Cloud Tasks config → inline with one warning
- [009-S2-IMPL-04] Legacy synchronous mode unchanged

### Retry and idempotency
- [FR-004] Retries with backoff; at most 2 model attempts per job (one retry, user decision 2026-11-10) (TC-5)
- [009-S2-IMPL-05] Between attempts the job is `pending`; `processing` only while a worker holds the claim
- [FR-009] Endpoint idempotent per job: completed / failed / skipped → 2xx without a model call (TC-10); a running claim → 503
- [009-S2-IMPL-06] Expired claim is taken over by the next delivery (TC-15); on `SIGTERM` the instance releases its claims
- [NFR-002] `max-dispatches-per-second` set; [NFR-003] 240 < 270 < 300 s

### Security
- [FR-009] Valid Google OIDC token, audience = backend URL, email = invoker SA; else 401 / 403; unconfigured → 404 (TC-11)

### Limits and workspace
- [009-S2-IMPL-07] 011-5b daily limits apply on both paths (check before dispatch)
- [FR-007] Workspace lists `pending`, `processing`, `failed`; stuck from DB timestamps

### Cleanup / docs
- [009-S2-IMPL-08] `docs/photo-validation-api.md`, `architecture.md`, `constitution-backend.md` describe dispatch, `processing`, the internal endpoint and env vars

---
*Based on Constitution - See `../../.ai_project_memory/constitution.md`*
