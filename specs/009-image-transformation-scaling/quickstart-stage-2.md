# Stage 2 Runbook — Cloud Tasks Dispatch

**Related**: `plan-stage-2.md`, `research.md` §10, `spec.md` §7 Stage 2

Nothing here runs on the development machine (FC-2). Steps run in **Cloud Shell**, GitHub, Cloud Run / Cloud SQL consoles, and the other machine (load test). There is no non-prod environment (Q7): everything is tested in prod behind the flag, first with load-test jobs only.

---

## 1. Migration 29 (before the new code is deployed)

Apply `city-alert-backend/docker/postgres-init/29-transformation-claim.sql` to the prod Cloud SQL database the same way as migration 28 (Cloud SQL Studio or `psql` from Cloud Shell). It only adds a nullable column and rebuilds one partial index; today's code ignores both.

Check:
```sql
SELECT column_name FROM information_schema.columns WHERE table_name = 'jobs' AND column_name = 'transformation_claimed_at';
SELECT indexdef FROM pg_indexes WHERE indexname = 'idx_jobs_transformation_queue';   -- contains 'processing'
```

## 2. Deploy the code, still inline

- GitHub repository variables `TRANSFORM_DISPATCH`, `TRANSFORM_CLOUD_TASKS_ENVIRONMENTS`, `TRANSFORM_INVOKER_SA`: **not set**.
- Push to `prod`. Behaviour must be identical to today: transformations in the background, `transformation_status` `pending` → `completed`.
- `curl -i -X POST https://<backend>/internal/transform/x` → **404** (endpoint off until configured).

## 3. Queue and service account (Cloud Shell)

```bash
cd city-alert-backend
gcloud config set project <PROJECT_ID>
bash scripts/setup-transform-queue.sh      # idempotent; prints the values for step 4
gcloud tasks queues describe image-transform --location europe-central2
```
Expect: `maxConcurrentDispatches: 4`, `maxDispatchesPerSecond: 1`, `maxAttempts: 3`, `minBackoff: 10s`, `maxBackoff: 300s`, `maxDoublings: 5`.

## 4. Canary: only load-test jobs through Cloud Tasks

GitHub repository variables:
- `TRANSFORM_INVOKER_SA` = `transform-invoker@<PROJECT_ID>.iam.gserviceaccount.com` (printed by the script)
- `TRANSFORM_CLOUD_TASKS_ENVIRONMENTS` = `loadtest`
- `TRANSFORM_DISPATCH`: still **not set** (players stay inline)

Re-run the deploy workflow. Check the endpoint protection (TC-11):
```bash
curl -i -X POST https://<backend>/internal/transform/x                                     # 401
curl -i -X POST -H "Authorization: Bearer $(gcloud auth print-identity-token)" \
  https://<backend>/internal/transform/x                                                    # 401 (wrong audience) or 403 (wrong account)
```

## 5. Load test through the queue (TC-6, TC-15 groundwork)

On the other machine:
```bash
node scripts/load-test-transformations.js \
  --base-url https://<backend> \
  --fixture ../city-alert-manager/tasks/test_kauno_burtininkas.json \
  --parallel 8 --yes
```
(prod `X_API_KEY` in the environment). Check:
- Cloud Run logs: `📨 Transformation for job … queued in Cloud Tasks`, then `POST /internal/transform/<id> 200`.
- Cloud Tasks console → queue `image-transform` → metrics: never more than 4 running.
- `summary.md`: all `completed`; the 5th–8th jobs finish one model call later than the first four.
- A player job during the test (if any) still shows the inline log lines.

Multi-instance check: temporarily `gcloud run services update city-alert-backend --region europe-central2 --min-instances 2`, repeat the run, confirm in logs that `/internal/transform` requests are served by two instance IDs, then set `--min-instances 1` back (the next GitHub deploy also resets it).

## 6. Deploy during a run (TC-7)

Start the load test with `--parallel 8`, and while transformations are running re-run the deploy workflow. Expected: every job ends `completed` (or `failed` after 2 model attempts); none stays `pending` / `processing` longer than ~15 min. Logs of the stopping instance: `Released N claimed transformation(s) on SIGTERM`; the interrupted jobs complete on the next delivery. Workspace → Transformations shows no stuck jobs.

## 7. Duplicate delivery (TC-10)

Take a job ID that is already `completed` and send one more task for it with the right token:
```bash
gcloud tasks create-http-task dup-test-$(date +%s) --queue image-transform --location europe-central2 \
  --url https://<backend>/internal/transform/<JOB_ID> --method POST \
  --oidc-service-account-email transform-invoker@<PROJECT_ID>.iam.gserviceaccount.com \
  --oidc-token-audience https://<backend>
```
Expected: `200`, log says already completed, no model call, `transformedUrl` unchanged.

## 8. Switch players to Cloud Tasks

- Set `TRANSFORM_DISPATCH=cloud-tasks`, re-run the deploy workflow.
- Logs for player jobs: `queued in Cloud Tasks`. Play one task in the app; the transformed photo arrives as before.
- Observe one week: failed / stuck transformations in the workspace, 429 / 503 lines in logs, Cloud Tasks queue metrics.

## 9. Rollback (TC-16)

- Delete `TRANSFORM_DISPATCH` (or set `inline`) and `TRANSFORM_CLOUD_TASKS_ENVIRONMENTS`, re-run the deploy → new jobs run inline again.
- Tasks already in the queue still get delivered and complete (the endpoint stays configured while `TRANSFORM_INVOKER_SA` is set). To stop them too: `gcloud tasks queues pause image-transform --location europe-central2`, then resume or purge later.

Stage 2 is done when prod has run one week on `cloud-tasks` without stuck or lost transformations (spec §7).
