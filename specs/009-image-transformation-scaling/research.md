# Research: Image Transformation Scaling

**Created**: 2026-11-03
**Related spec**: `spec.md` (same folder)

Findings gathered on 2026-11-03 while looking into why two parallel image transformations fail. External facts were read from Google documentation on that date; items marked **[UNVERIFIED]** come from third-party sources or could not be confirmed on an official page.

---

## 1. Current Implementation (city-alert-backend)

| Item | Location | Observation |
|------|----------|-------------|
| Vertex AI client | `src/services/validationProcessor.js:13` | `@google-cloud/vertexai`, `location: process.env.VERTEX_AI_LOCATION \|\| 'us-central1'` (single region) |
| Model | `validationProcessor.js#transformImage():165` | `gemini-2.5-flash-image` via `vertexAI.preview.getGenerativeModel` |
| Concurrency guard | `validationProcessor.js#TransformationSemaphore:43` | In-memory FIFO, `VERTEX_AI_MAX_CONCURRENT` default `1` |
| Retry | `validationProcessor.js#transformImageWithSemaphore():117` | `MAX_TRANSFORM_ATTEMPTS = 2`; on 429 a fixed 30 s cooldown (`RATE_LIMIT_COOLDOWN_MS`), on timeout immediate re-queue |
| 429 detection | `validationProcessor.js#isRateLimitError():97` | `code === 429`, `status === 'RESOURCE_EXHAUSTED'` or message match |
| Background start | `validationProcessor.js#runBackgroundTransformation():310` | Called via `setImmediate()` after the validation response; result merged into `result_json`, `transformation_status` `pending → completed/failed` |
| Cost calculation | `validationProcessor.js#transformImage():272-273` | Output priced at `$0.00126 / 1K` tokens — see §5 |
| Queue snapshot | `validationProcessor.js#getTransformationQueueSnapshot():87` | Per-process only; workspace orphan detection relies on it (`workspaceRoutes.js:708`, `workspaceService.js:1083`) |
| Second processor | `src/services/transformationProcessor.js` | Same client and model, not imported anywhere in `src/` — appears unused |
| `jobs` table | `docker/postgres-init/01-init.sql` | No link to game, mission or payment status |

**Mobile consumption** (city-alert):
- `hooks/useTransformedImageFetch.ts` fetches `transformedUrl` later, when a task that references another task's transformed image is opened (`components/task/TaskStartScreen.tsx:164-165`, `transformedImage` / `reward.transformedImage`).
- `hooks/usePhotoValidationPolling.ts:115` and `hooks/usePhotoValidationAutoResume.ts:159` also read `transformedUrl` from the validation result.
- So part of the transformed images is needed only when the player reaches a later task, not seconds after validation.

## 2. Why the Second Parallel Call Fails

The exact error text was not captured in this session. Assuming it is the 429 the code already detects:

- On Vertex AI pay-as-you-go, `gemini-2.5-flash-image` runs on **Standard PayGo / dynamic shared quota**. There is no fixed per-project quota ("Fixed quota: not supported" on the model page).
- A 429 means "temporary high contention for a specific shared resource", not a fixed limit being hit. Raising a quota does not help.
- Throughput protection comes from **usage tiers**, set per organization from the rolling 30-day spend and measured in TPM on the **global** endpoint:

  | Family | Tier 1 | Tier 2 | Tier 3 | Tier 4 |
  |--------|--------|--------|--------|--------|
  | Gemini Flash / Flash-Lite | 2M TPM | 4M TPM | 10M TPM | 50M TPM |
  | Gemini Pro | 500K TPM | 1M TPM | 2M TPM | 10M TPM |

  Traffic within the tier sees "minimal to no 429 errors"; traffic above it is served at lower priority, not dropped.
- Single-region endpoints have the least headroom and the highest 429 likelihood; multi-region (`us`, `eu`) more; `global` the most.
- Bursts within a second can be throttled even when the per-minute average is within the tier — Google recommends exponential backoff and smoothing traffic.

**Hypothesis [UNVERIFIED]:** the organization's spend is below the lowest tier, so all requests run at lowest priority, on a single region (`us-central1`). That would explain why even two parallel calls fail. Not confirmed; it is unknown whether image models count toward the Flash tier thresholds, and what spend Tier 1 requires.

## 3. Scaling Limits of the Current Design

1. **Per-process semaphore.** Each Cloud Run instance has its own semaphore; N instances give N concurrent calls and no global limit.
2. **`setImmediate` after the response.** If the Cloud Run service does not have CPU always allocated, CPU is throttled after the response is sent. On scale-down or deploy the in-memory queue is lost and jobs stay `pending` (the reason for the workspace orphan detection).
3. **FIFO only.** No way to serve paid missions or urgently needed images first.

## 4. Options and Cost

**Base price** (pay-as-you-go, same on Vertex and AI Studio): 1 image = 1290 output tokens ≈ **$0.039 per image** for `gemini-2.5-flash-image`. Batch is about half the price but asynchronous (minutes to hours) — not suitable for gameplay. Example: 1,000 transformations per month ≈ $39.

| Option | Effect on 429 | Cost | Assessment |
|--------|---------------|------|------------|
| `global` endpoint | Largest capacity pool, recommended by Google | No change | Do first; for `gemini-3.1-flash-lite-image` it is the only endpoint |
| Exponential backoff with jitter | Short retries usually succeed under DSQ | No change | Do together with `global` |
| Priority PayGo | More consistent than Standard PayGo; community reports of 429 still occurring on fast ramp-ups | Premium over Standard **[UNVERIFIED price]** | Candidate for paid / urgent traffic |
| Flex PayGo | For latency-tolerant traffic | Cheaper than Standard **[UNVERIFIED price]** | Candidate for free / later-needed images; only on `gemini-3.1-flash-lite-image` |
| Provisioned Throughput | Guaranteed capacity | 1 GSU = 2,690 tokens/s; output image token burns ×100 → 1 image ≈ 129,000 GSU tokens → **1 GSU ≈ 1 image per ~48 s**. GSU price not on the official page; third-party figure $2.74–7.14 per GSU-hour **[UNVERIFIED]** → ~$2,000–5,200 per month; minimum term 1 week | Not worth it at current volume |
| Gemini Developer API (AI Studio key) | Fixed per-project RPM per tier, visible in console; Tier 1 RPM for image model 500 **[UNVERIFIED]** | Same per-image price | Predictable but hard limits; forum reports of paid Tier 1 projects getting `429 limit: 0` on `gemini-3.1-flash-lite-image` — stay on Vertex |

## 5. Cost Calculation Bug

`validationProcessor.js#transformImage():272-273`:

```js
// Input: $0.000315 per 1K tokens, Output: $0.00126 per 1K tokens
const inputCost = (inputTokens / 1000) * 0.000315;
const outputCost = (outputTokens / 1000) * 0.00126;
```

Actual output price is ~$30 / 1M tokens = $0.03 / 1K. Stored `cost` for one image is ~$0.0016 instead of ~$0.039 — about **24× too low**. Input is listed at ~$0.30 / 1M = $0.0003 / 1K, close to the coded value. Any spending analysis based on `usage_json` / `transformationUsage.cost` underestimates image spend.

## 6. Model Lifecycle

- `gemini-2.5-flash-image` is **deprecated and will be retired on 2027-03-15** (Vertex model page). Google recommends **Gemini 3.1 Flash-Lite Image**.
- The `@google-cloud/vertexai` SDK generative modules are deprecated in favour of `@google/genai`, which supports both Vertex and the Developer API with the same code.

### Gemini 3.1 Flash-Lite Image ("Nano Banana 2 Lite")

| | `gemini-2.5-flash-image` (current) | `gemini-3.1-flash-lite-image` |
|---|---|---|
| Status | Deprecated, retired 2027-03-15 | Recommended replacement; launch stage not stated |
| Endpoints | Regional / multi-region | **`global` only** |
| Tokens per output image | 1290 | 1120 (1K, ~1 MP) |
| Tokens per input image | — | 1120 |
| Price per image | ~$0.039 | **~$0.034** |
| Consumption | Standard PayGo, PT, batch | Standard, **Flex**, **Priority** PayGo, PT, batch |
| Fixed quota | Not supported | Not supported |
| Output resolution | ~1 MP | 1K only (frontend already resizes to 1024 px, `validationProcessor.js:229-236`) |
| Image input / editing | Yes, up to 3 input images | Yes, multi-turn, up to 14 input images, 7 MB inline |

No public reports of 429 problems with `gemini-3.1-flash-lite-image` on Vertex were found. The model is new; absence of reports is not evidence.

**Open for experiment:** output quality with the existing transformation prompts ("Lite" is the fastest model), and real parallelism without 429.

## 7. Prioritisation Idea

Priority from two inputs, decided on the backend (never trusted from the client):

1. **Paid vs free mission** — paid first.
2. **When the image is needed:**
   - shown right after validation → urgent;
   - shown only in a later task or at the end (`transformedImage` / `reward.transformedImage` references in mission JSON) → can wait;
   - not shown anywhere → lowest.

**Queue options:**

| Option | Priorities | Survives restart | Global limit across instances | Extra infra |
|--------|-----------|------------------|-------------------------------|-------------|
| In-memory semaphore (current) | No (FIFO) | No | No | None |
| In-memory priority queue | Yes | No | No | None |
| Postgres queue (`FOR UPDATE SKIP LOCKED`) | Yes (`ORDER BY`) | Yes | Yes (with a concurrency cap) | None — reuses `jobs` |
| Cloud Tasks | No (needs one queue per priority) | Yes | Yes (`maxConcurrentDispatches`) | GCP queue + internal endpoint |

Postgres fits best: priorities are an `ORDER BY`, the queue survives deploys, the workspace transformation view already reads `jobs`. Starvation of free missions under load is prevented by aging (priority rises after N minutes of waiting).

```sql
SELECT id FROM jobs
WHERE transformation_status = 'pending'
ORDER BY transformation_priority, created_at
LIMIT 1
FOR UPDATE SKIP LOCKED;
```

With `gemini-3.1-flash-lite-image`, priority can also select the consumption option: urgent/paid → Standard or Priority PayGo, free/later → Flex.

## 8. Sources

- Vertex AI – Gemini 2.5 Flash Image: https://docs.cloud.google.com/vertex-ai/generative-ai/docs/models/gemini/2-5-flash-image
- Vertex AI – Gemini 3.1 Flash-Lite Image: https://docs.cloud.google.com/gemini-enterprise-agent-platform/models/gemini/3-1-flash-lite-image
- Vertex AI – Dynamic shared quota / Standard PayGo: https://docs.cloud.google.com/vertex-ai/generative-ai/docs/dynamic-shared-quota
- Vertex AI – Consumption options: https://docs.cloud.google.com/vertex-ai/generative-ai/docs/deploy/consumption-options
- Vertex AI – Provisioned Throughput supported models: https://docs.cloud.google.com/vertex-ai/generative-ai/docs/provisioned-throughput/supported-models
- Google Cloud pricing: https://cloud.google.com/vertex-ai/generative-ai/pricing
- Google Cloud blog – robust and cost-effective gen AI strategy: https://cloud.google.com/blog/products/ai-machine-learning/build-a-robust-and-cost-effective-gen-ai-strategy
- Gemini API rate limits: https://ai.google.dev/gemini-api/docs/rate-limits
- Third-party GSU price [UNVERIFIED]: https://flexprice.io/pricing-index/google-vertex-ai
- Third-party pricing / RPM [UNVERIFIED]: https://developer.puter.com/tutorials/gemini-api-pricing/, https://blog.picassoia.com/gemini-image-api-pricing-rate-limits-resolution-and-python
- LiteLLM – Vertex AI PayGo and Priority: https://docs.litellm.ai/docs/tutorials/vertex_ai_pay_go
- Forum – 429 on Vertex AI: https://discuss.google.dev/t/are-you-getting-429-resourceexhausted-errors-on-vertex-ai-here-are-few-things-to-try/340031
- Forum – `429 limit: 0` on `gemini-3.1-flash-lite-image` (Developer API): https://discuss.ai.google.dev/t/bug-paid-tier-1-project-incorrectly-using-free-tier-quota-429-limit-0-on-gemini-3-1-flash-lite-image/177634

## 9. Stage 1 Findings: `@google/genai` (2026-11-09)

Read from the published package (installed in a scratch folder, not in the project) and Google docs.

### 9.1 Version

- Latest `@google/genai` is **3.0.0** (published 2026-11-06) with `engines.node >= 22`. Prod runs Node 20 (`Dockerfile` `node:20-alpine`, CI `node-version: '20'`).
- **Decision (updated 2026-11-09):** `^3.0.0` after the backend moves to Node 24 (stage 0b, `migration-analysis.md` §10). Fallback `^2.32.0` (2026-10-29, `engines.node >= 20`) if stage 1 ships first; the parts of the API used here are the same in both.
- 3.0.0 breaking changes do not affect us: Node ≥ 22; default Developer API version `v1` (Vertex clients unaffected); a type change in `interactions`.
- Dependencies of 2.32.0: `google-auth-library` ^10, `p-retry`, `protobufjs`, `ws`.

### 9.2 Client and call

- `new GoogleGenAI({ vertexai: true, project, location })`. With `location: 'global'` the base URL is `https://aiplatform.googleapis.com/`, otherwise `https://{location}-aiplatform.googleapis.com/`.
- Without explicit `project` / `location` the SDK reads `GOOGLE_CLOUD_PROJECT` / `GOOGLE_CLOUD_LOCATION` and defaults location to `global`. The backend uses `GOOGLE_CLOUD_PROJECT_ID`, so both are passed explicitly.
- Call: `ai.models.generateContent({ model, contents, config: { responseModalities: ['TEXT', 'IMAGE'], httpOptions: { timeout } } })`. The response has `candidates` and `usageMetadata` directly (no `.response` wrapper as in `@google-cloud/vertexai`).
- Image-only output is not supported for these models; `TEXT` and `IMAGE` are both requested (Google image-generation docs).

### 9.3 Errors

- HTTP errors throw `ApiError` (`name: 'ApiError'`, numeric `status`, `message` = JSON of the error body, e.g. `{"error":{"code":429,"status":"RESOURCE_EXHAUSTED",...}}`).
- Today's `isRateLimitError` still matches through the message text (`'429'`, `'RESOURCE_EXHAUSTED'`); `err.status === 429` is added as the primary check.
- `httpOptions.timeout` aborts the fetch through an `AbortController`; the error is an `AbortError`, not `UND_ERR_HEADERS_TIMEOUT`. Today's `isTimeoutError` would classify it as non-retryable → add `err.name === 'AbortError' || err.name === 'TimeoutError'`.

### 9.4 Retry

- The SDK retries only when `httpOptions.retryOptions` is passed (defaults then: 5 attempts, 1 s initial, ×2, max 60 s, jitter, codes 408 / 429 / 5xx).
- **Decision for stage 1:** do not pass `retryOptions`. The semaphore retry stays the only retry, so behaviour and cost per failure stay as today. Stage 2 lets Cloud Tasks retry.

### 9.5 Usage metadata

`usageMetadata` fields used: `promptTokenCount`, `candidatesTokenCount`, `candidatesTokensDetails[]` (`{ modality: 'TEXT' | 'IMAGE', tokenCount }`), `thoughtsTokenCount`, `totalTokenCount`.

### 9.6 Prices (USD per 1M tokens)

| Model | Input | Text output | Image output | Per 1K image | Source |
|-------|-------|-------------|--------------|--------------|--------|
| `gemini-2.5-flash-image` | 0.30 | 2.50 | 30.00 | ~$0.039 (1,290 tokens) | §4, §5 |
| `gemini-3.1-flash-lite-image` | 0.25 | 1.50 | 30.00 | ~$0.0336 (1,120 tokens) | third-party listings **[UNVERIFIED]** |
| `gemini-3.1-flash-image` | — | — | 60.00 | ~$0.067 | third-party **[UNVERIFIED]**, not in the stage 1 price table |

The official Vertex pricing page could not be read with the fetch tool (truncated). Confirm the 3.1 Flash-Lite Image row there during rollout (`quickstart-stage-1.md` step 4).

Sources: https://www.npmjs.com/package/@google/genai, https://docs.cloud.google.com/vertex-ai/generative-ai/docs/multimodal/image-generation, https://www.getmaxim.ai/bifrost/llm-cost-calculator/provider/vertex_ai/model/gemini-3.1-flash-lite-image, https://www.edenai.co/models/gemini-3-1-flash-lite-image

---

## 10. Stage 2 Findings: Cloud Tasks dispatch (2026-11-10)

### 10.1 Versions (npm, 2026-11-10)
- `@google-cloud/tasks` **7.3.1**, `engines.node >= 22` → fine on Node 24 (stage 0b).
- `google-auth-library` **11.3.4** latest; `@google/genai` 3.0.0 already pulls **10.9.1**, `@google-cloud/storage` pulls 9.15.1. Decision: pin `google-auth-library ^10.9.1` so the direct dependency dedupes with the one `@google/genai` uses (only `OAuth2Client.verifyIdToken` is needed; it exists in 9–11).
- Source: `npm view`, `npm ls google-auth-library`.

### 10.2 Location
- `europe-central2` (Warsaw) is a supported Cloud Tasks location — same region as Cloud Run, no cross-region hop.
- Source: https://docs.cloud.google.com/tasks/docs/locations

### 10.3 HTTP target tasks
- Headers on every request: `X-CloudTasks-QueueName`, `X-CloudTasks-TaskName`, `X-CloudTasks-TaskRetryCount` (first attempt `0`), `X-CloudTasks-TaskExecutionCount`, `X-CloudTasks-TaskETA`; sometimes `X-CloudTasks-TaskPreviousResponse`, `X-CloudTasks-TaskRetryReason`. Docs: headers "should not be used as sources of identity" → identity only from the OIDC token; `TaskRetryCount` is used only to decide "last attempt".
- Auth: per task `oidcToken: { serviceAccountEmail, audience }`. Docs give no default audience → set `audience` explicitly to the backend base URL and verify exactly that.
- Handler timeout (dispatch deadline): default 10 min, max 30 min. Set `dispatchDeadline` 270 s: model timeout 240 s < 270 s < Cloud Run `--timeout 300` (NFR-003).
- A task is deleted after a successful (2xx) response; other responses are retried with the queue's backoff.
- IAM: task creator needs **Cloud Tasks Enqueuer** and **Service Account User** on the invoker service account; the handler side needs **Cloud Run Invoker** for that account (the service is `--allow-unauthenticated`, so the app's own OIDC check is the real gate; the role is still granted so the service can later drop public access for `/internal`). Service account and queue must be in the same project.
- Source: https://docs.cloud.google.com/tasks/docs/creating-http-target-tasks

### 10.4 Queue config
- `max-attempts` includes the first attempt; `min-backoff` / `max-backoff` bound the wait; `max-doublings` doubles the interval up to that count, then linear, capped at `max-backoff`; `max-retry-duration` also caps retries.
- `max-concurrent-dispatches` = tasks running at once for the queue (global across instances); `max-dispatches-per-second` = token refill rate (smoothing, NFR-002).
- Source: https://docs.cloud.google.com/tasks/docs/configuring-queues

### 10.5 Deduplication
- "Cloud Tasks remembers task names for up to 24 hours after the task has been deleted from the queue." Task name `transform-<jobId>` → a second enqueue for the same job fails with `ALREADY_EXISTS`, which is treated as success. Job IDs are unique (nanoid), so the 24 h window never blocks a real job.
- Source: https://docs.cloud.google.com/tasks/docs/dual-overview

### 10.6 Retry budget vs. claim lease (design consequence)
- Initial proposal: 5 attempts, backoff 10–300 s. With doubling, retries land at ≈ 10, 30, 70, 150 s after the first failure.
- If an instance dies mid-call (TC-7), its claim stays valid for the lease (300 s = Cloud Run request timeout). Re-deliveries inside the lease must be answered "busy, retry later" (503), not 2xx — a 2xx would delete the task and leave the job in `processing` forever.
- With only 5 queue attempts all re-deliveries could fall inside the lease and the task would be dropped. Decision: **two budgets** — the app marks a job `failed` after `TRANSFORM_MAX_ATTEMPTS=5` real model attempts (the user's 5), while the queue's `max-attempts` is **10** (≈ 25 min with `max-backoff` 300 s) so "busy" answers during a lease never exhaust the task. Alternatives considered: shorter lease (unsafe: a running call could be taken over), self-rescheduling a new task at lease expiry (more code), a sweeper job (extra scheduler) — rejected for stage 2.
- **Revised 2026-11-10 (user):** retries are not important — at most one retry, a missing transformation is acceptable. Final design: app `TRANSFORM_MAX_ATTEMPTS=2`, queue `max-attempts` **3**; the long queue budget is replaced by **releasing claims on `SIGTERM`** (deploy / scale-in), so an interrupted attempt is picked up by the next delivery immediately. Only a crash without `SIGTERM` can leave a job `processing`; it is shown as stuck in the workspace and simply has no transformation.

### 10.7 Local testing limits
- Cloud Tasks cannot call `localhost`; there is no official emulator. Offline here: unit tests with mocked `@google-cloud/tasks` / `google-auth-library`, and an integration test of the claim SQL against a **loopback** Postgres only (guarded). End-to-end only in prod behind the canary flag (Q7).
