# Migration Analysis: Image Model, Endpoint and Runtime

**Created**: 2026-11-09
**Related**: `spec.md`, `research.md` (same folder)

Answers three questions: how to move off `gemini-2.5-flash-image`, whether the `global`-only endpoint of the new model is acceptable, and whether transformations should move to a serverless function. Also covers the constraint that this machine is for implementation only. Items marked **[UNVERIFIED]** come from third-party sources or could not be confirmed on an official page on 2026-11-09.

---

## 1. Model Status (checked 2026-11-09)

| Model | Status | Endpoints (Standard PayGo) | ML processing | Price per 1K image |
|-------|--------|----------------------------|---------------|--------------------|
| `gemini-2.5-flash-image` (current) | Deprecated, **retired 2027-03-15**; Google says "Migrate to Gemini 3.1 Flash-Lite Image" | regional / multi-region | EU multi-region available | ~$0.039 |
| `gemini-3.1-flash-lite-image` | Recommended replacement; launch stage **not stated** on the model page | **`global` only** | Not listed in the data-residency table | ~$0.034 |
| `gemini-3.1-flash-image` ("Nano Banana 2") | Launch stage not stated | `global`, `us`, `eu` (Priority PayGo: `global` only) | EU multi-region available | ~$0.067 **[UNVERIFIED, secondary source]** |

Both 3.1 models: 1,120 tokens per 1K output image and per input image; no fixed quota.

## 2. What Prod Actually Uses Today

- `deploy-prod.yml` deploys with `--set-env-vars` and does **not** set `VERTEX_AI_LOCATION`. `--set-env-vars` replaces all variables, so prod falls back to the code default `us-central1` (`validationProcessor.js:15`). The `europe-west4` value in `scripts/deploy-image.sh:128` is not used by the GitHub deploy.
- Prod validation is `IMAGE_VALIDATION=openai`, so every player photo is already sent to OpenAI (US).
- Cloud Run: `europe-central2`, `--min-instances 1`, `--max-instances 2`, no `--no-cpu-throttling` (request-based billing).

So player photos are **already processed outside the EU** for both validation and transformation.

## 3. Is `global` Acceptable?

Google's data-residency page: requests to a `global` endpoint "may be processed in any Google Cloud location around the world" and "don't provide regional isolation or data residency guarantees". Data at rest (GCS bucket) stays where it is.

| Aspect | Assessment |
|--------|------------|
| Privacy / GDPR | No change versus today: transformation already runs in `us-central1`, validation at OpenAI. The privacy policy (`city-alert-web/src/app/(en)/rules/privacy/page.tsx` §6) lists "Google Vertex AI (Gemini) – for photo transformation" and makes no residency promise, so no text change is needed for this feature. The policy says nothing about transfers outside the EEA; that gap already exists for OpenAI and is out of scope here. |
| 429 / capacity | Better: `global` is the largest pool and the one usage tiers are measured on. |
| Latency | Irrelevant next to 10–30 s image generation. |
| Lock-in | `global`-only means no fallback region for this model. If the endpoint fails, the fallback is the other model (`gemini-3.1-flash-image` on `eu`), not another region. |

**Conclusion:** `global` is acceptable. If EU-only processing becomes a requirement later, use `gemini-3.1-flash-image` on `eu` at roughly twice the price; keep model and location in environment variables so that switch needs no code change.

## 4. Code Changes for the Migration

| Item | Current | Target |
|------|---------|--------|
| SDK | `@google-cloud/vertexai` ^1.10.0 (generative modules deprecated) | `@google/genai` — **new dependency, needs approval** |
| Client | `new VertexAI({ project, location })` | `new GoogleGenAI({ vertexai: true, project, location: 'global' })` |
| Call | `vertexAI.preview.getGenerativeModel({ model }).generateContent(payload)` | `ai.models.generateContent({ model, contents, config: { responseModalities: ['TEXT', 'IMAGE'] } })` |
| Model | hard-coded `'gemini-2.5-flash-image'` (`validationProcessor.js:165`, `:280`) | `TRANSFORM_MODEL` env, default switched only after the experiment |
| Location | `VERTEX_AI_LOCATION` default `us-central1` (shared with `geminiValidator.js`) | separate `TRANSFORM_LOCATION`, default `global`, so validation config is not affected |
| Response parsing | `result.response.candidates[0].content.parts` | `response.candidates[0].content.parts` (no `.response` wrapper); usage in `response.usageMetadata` |
| Cost | `$0.00126 / 1K` output (~24× too low, `research.md` §5) | price table per model ID |
| Timeout | SDK option `{ timeout: 240000 }` | `httpOptions.timeout` **[UNVERIFIED field name — check SDK docs during implementation]** |

Other users of the old SDK:
- `src/services/transformationProcessor.js` — not imported anywhere; delete instead of migrating (Q6).
- `src/services/geminiValidator.js` — defaults to `gemini-1.5-flash-002` / `gemini-pro-vision`, both long retired; prod uses OpenAI. Out of scope here, but the old SDK can only be removed from `package.json` once this file is migrated or deleted. Decision needed.
- `scripts/test-transform-direct.js`, `scripts/test-vertex-direct.js` — manual scripts; replace with the experiment script (§7).

The output format of the new model must be checked in the experiment: the code expects a PNG `inlineData` part and then resizes with Sharp.

## 5. Should Transformations Move to a Serverless Function?

Google's "Lambda" is **Cloud Run functions** — they run on Cloud Run, the same platform the backend already uses. Moving the code alone does not fix 429s (those come from Vertex capacity). What it can fix is how the work is triggered, retried and limited.

**The real problem with today's runtime:** transformation runs via `setImmediate()` after the HTTP response. With request-based billing Cloud Run throttles CPU outside requests, so background work only progresses while other requests happen to be running, and it is lost on scale-down or deploy. This affects any in-process queue, including the Postgres queue proposed in `research.md` §7 — a polling worker also needs CPU outside requests.

| Option | How it works | Retries / backoff | Global concurrency limit | Priorities | Survives deploy | New infra | Cost |
|--------|--------------|-------------------|--------------------------|------------|-----------------|-----------|------|
| A. Keep in-process + `--no-cpu-throttling` | today's code, CPU always on | own code | no (per instance) | own code | no | none | instance-based billing for the min instance **[UNVERIFIED amount]** |
| B. Postgres queue + in-process poller | `SKIP LOCKED` claim loop | own code | yes | `ORDER BY` | yes | none | needs A's CPU setting too |
| **C. Cloud Tasks → HTTP endpoint** | backend enqueues a task per job; Cloud Tasks calls `POST /internal/transform/:jobId` | built in (exponential backoff, max attempts) | yes (`maxConcurrentDispatches` per queue) | one queue per priority, each with its own concurrency | yes | 2 queues + IAM | first 1M operations/month free **[UNVERIFIED]** |
| D. Pub/Sub → Cloud Run function | function per message | Pub/Sub redelivery | only via max instances | no | yes | topic + function + separate deploy | low |
| E. Cloud Run worker pool | long-running puller | own code | yes | own code | yes | separate deploy | always-on instance; GA in 2026-04 **[UNVERIFIED]** |

**Recommendation: C (Cloud Tasks), target endpoint inside the existing backend.**
- Each transformation becomes a normal HTTP request, so Cloud Run allocates CPU and the request timeout (300 s) covers the 240 s model timeout.
- Retries with exponential backoff, the global concurrency cap and survival across deploys come from Cloud Tasks; most of the semaphore and retry code in `validationProcessor.js` (`TransformationSemaphore`, `transformImageWithSemaphore`) can be removed rather than extended.
- Priorities: queue `transform-high` (paid or needed right away) and queue `transform-low` (free or needed later), with separate `maxConcurrentDispatches`. This reserves capacity for paid missions instead of strict ordering, and free missions cannot starve, so the aging logic (FR-003, TC-3) is not needed. Later, `transform-low` can use Flex PayGo.
- Only one deployable; no separate function to build, test or deploy from another machine.
- The backend is `--allow-unauthenticated`, so the internal endpoint must verify the Cloud Tasks OIDC token (service account audience) and reject everything else.
- The DB stays the source of truth for status: `jobs.transformation_status` as today; the endpoint is idempotent (skip if already `completed`).

A separate Cloud Run function (D) is worth it only if transformation should scale or be deployed independently of the backend. At 1–2 instances and current volume it adds a second deploy pipeline without a benefit.

**Effect on `spec.md`:** FR-005 (Postgres queue) and the aging part of FR-003 / TC-3 would be replaced by Cloud Tasks queues. Schema change shrinks to what priority needs (link job → mission / paid flag, Q2); claim columns are not needed. Cloud Tasks is listed as out of scope in the current spec — that has to be reversed in the spec update.

## 6. Migration Phases

1. **Experiment** (Cloud Shell, §7) — quality and parallel 429 behaviour of `gemini-3.1-flash-lite-image` on `global` vs current model; capture the real error of the second parallel call (Q3).
2. **Model switch behind env vars** — `@google/genai`, `TRANSFORM_MODEL`, `TRANSFORM_LOCATION`, correct cost table, delete `transformationProcessor.js`. Deployed with defaults equal to today's behaviour; switched by changing env vars on Cloud Run. Rollback = change env vars back. Must be live before 2027-03-15.
3. **Cloud Tasks dispatch** — `TRANSFORM_DISPATCH=inline|cloud-tasks`, internal endpoint, queues + IAM via a gcloud script. Same switch-and-rollback approach.
4. **Priorities** — needs Q1/Q2 answered; maps a job to `transform-high` / `transform-low`.

Phases 2 and 3 are independent; phase 2 has the deadline.

## 7. Working Under the "Implementation Only on This Machine" Constraint

Nothing is run from this machine. Everything that needs credentials, network or a database runs on the other machine or in GCP.

| Activity | Where | How |
|----------|-------|-----|
| Code + unit tests | this machine (write only) | SDK and Cloud Tasks client mocked in Jest |
| Unit / integration tests | other machine or CI | today CI runs no Jest (`deploy-prod.yml`, `e2e-tests.yml`); add a test job before deploy so tests run in GitHub Actions |
| Model experiment | **Cloud Shell** | `scripts/experiment-image-models.js`: same photos and prompts, both models, 1/3/5/10 parallel calls; writes outputs and a latency / 429 table to GCS; uses ADC, no keys in the repo |
| Infra (queues, IAM, env vars) | Cloud Shell | `scripts/setup-transform-queues.sh` (idempotent `gcloud tasks queues create/update`, service account, `run.invoker`) |
| Rollout | Cloud Run console / other machine | flip `TRANSFORM_MODEL`, `TRANSFORM_LOCATION`, `TRANSFORM_DISPATCH`; watch logs and workspace transformation view |
| Code transfer | per `city-alert-tools/git-transfer.js` | keep each phase a small, self-contained staged diff |

Because nothing can be tried here, each phase must ship with defaults that keep current behaviour, and every switch must be an environment variable.

## 8. Decisions Needed

- D1: Approve new dependency `@google/genai` (and later `@google-cloud/tasks`).
- D2: `global` endpoint accepted (§3)? Alternative: `gemini-3.1-flash-image` on `eu`, ~2× price.
- D3: Cloud Tasks (C) instead of Postgres queue (B) — changes FR-005, FR-003, TC-3 and Out of Scope.
- D4: `geminiValidator.js` — migrate to the new SDK or delete (prod uses OpenAI)?
- D5: Add a Jest job to GitHub Actions so tests run in the cloud?

## 9. Sources

- Gemini 2.5 Flash Image (deprecation 2027-03-15): https://docs.cloud.google.com/vertex-ai/generative-ai/docs/models/gemini/2-5-flash-image
- Gemini 3.1 Flash-Lite Image (`global` only): https://docs.cloud.google.com/gemini-enterprise-agent-platform/models/gemini/3-1-flash-lite-image
- Gemini 3.1 Flash Image (`global`, `us`, `eu`): https://docs.cloud.google.com/vertex-ai/generative-ai/docs/models/gemini/3-1-flash-image
- Data residency, global endpoint: https://docs.cloud.google.com/vertex-ai/generative-ai/docs/learn/data-residency
- Image generation with `@google/genai`: https://docs.cloud.google.com/vertex-ai/generative-ai/docs/multimodal/image-generation
- Gemini 3.1 Flash Image price [UNVERIFIED, secondary]: https://www.getmaxim.ai/bifrost/llm-cost-calculator/provider/vertex_ai/model/gemini-3.1-flash-image
- Cloud Run worker pools GA [UNVERIFIED]: https://machineherald-io.pages.dev/article/2026-05/20-google-cloud-run-worker-pools-reach-ga-with-open-source-crema-autoscaler-and-blackwell-gpu-support

## 10. Pre-stage Candidate: Node.js Upgrade (2026-11-09)

**Trigger:** `@google/genai` 3.0.0 requires Node ≥ 22; prod runs Node 20 (`Dockerfile` `node:20-alpine`, `deploy-prod.yml` `node-version: '20'`).

### Why it matters beyond the SDK

- **Node 20 reached end of life on 2026-04-30.** The prod image has received no Node security fixes for six months. This is a reason to upgrade on its own, independent of feature 009.
- Node 22: end of life 2027-04-30 (under six months left). Node 24: LTS, end of life 2028-04-30. Node 26: newest line, LTS from late October 2026, end of life 2029-04-30 (third-party schedules; confirm on nodejs.org).
- Cloud Run runs our own Docker image, so Google does not force the upgrade (that applies to managed runtimes such as Cloud Run functions) — nothing breaks if we wait, but nothing gets patched either.

### What `@google/genai` 3.x gives

Little for this feature. Breaking changes in 3.0.0: minimum Node 22; default **Developer API** version `v1` instead of `v1beta` (Vertex clients with `vertexai: true` are unaffected, still `v1beta1`); a type change in `interactions`. No image-model changes. Moving from `^2.32.0` to `^3` later is a version bump plus a test run.

### Compatibility of the backend (checked in `node_modules` and source)

| Item | Result |
|------|--------|
| `bcrypt` 5.1.1 | N-API v3 prebuilt binary — ABI-stable, same binary on Node 24 |
| `sharp` 0.34.5 | `engines: >=21` ok; N-API prebuilt for linuxmusl |
| `pg`, `jsonwebtoken`, `@google-cloud/storage` 7.22, `nodemailer`, `nanoid`, `express-rate-limit` | engines allow ≥ 22 / 24 |
| `node-fetch` 2.7 | works; pulls `tr46` → core `punycode` → a one-time `DEP0040` deprecation warning in logs on Node ≥ 21. Optional follow-up: use global `fetch` |
| Source scan (`src`, `scripts`, `__tests__`) | no `assert { type }` imports, `url.parse`, `new Buffer`, `SlowBuffer`, `process.binding`, `createCipher` |
| `@types/node` | already ^25 |
| Unit tests | already run on Node 25 on the development machine (2026-11-05/06) |
| Jest ESM | still needs `--experimental-vm-modules` (unchanged scripts) |

### Change set

- `Dockerfile`: `FROM node:24-alpine`.
- `deploy-prod.yml`: `node-version: '24'`.
- `package.json`: `"engines": { "node": ">=24" }` (documents the runtime; npm only warns).
- Docs: `constitution-backend.md`, `city-alert-backend/README.md` prerequisites.

Complexity: **LOW** (3 files, no code changes expected).

### Verification and rollback (FC-2: not on the development machine)

- Other machine / CI: `npm ci`, `npm run typecheck`, `npm test` on Node 24.
- Cloud Build builds the image (native modules install inside `node:24-alpine`); `/health` check in the workflow.
- Prod smoke: login, game start, photo validation, one transformation, Montonio/Paysera webhook log check, workspace login (bcrypt).
- Rollback: route Cloud Run traffic to the previous revision (immediate, no rebuild), then revert the commit.

### Recommendation

Do it as **Stage 0b, before stage 1**: it fixes an unpatched runtime, is small and has an instant rollback. Stage 1 then uses `@google/genai` `^3` directly. If the upgrade is delayed, stage 1 does not wait: it ships with `^2.32.0` and the bump follows later.

Target **Node 24**, not 22: 22 leaves only ~6 months of support. Node 26 is possible but has just become LTS; 24 is the lower-risk choice.

Sources: https://github.com/googleapis/js-genai/releases/tag/v3.0.0, https://dev.to/matheus_releaserun/nodejs-20-end-of-life-migration-playbook-for-april-30-2026-2onh, https://dev.to/endoflifeai/nodejs-22-lts-eol-date-support-timeline-and-what-comes-next-30dm, https://www.herodevs.com/blog-posts/node-js-v20-goes-eol-april-30----and-your-cloud-provider-is-pulling-the-plug-the-next-day
