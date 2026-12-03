# Stage 1 Runbook — Verification and Rollout

**Related**: `plan-stage-1.md`, `spec.md` §7 Stage 1

Nothing here is run on the development machine (FC-2). Steps 1–3 run in **Cloud Shell** (or the other machine with ADC), steps 4–7 in GitHub / Cloud Run / workspace.

---

## 1. Prepare (Cloud Shell)

```bash
git clone <city-alert-backend repo> && cd city-alert-backend
git checkout <branch with stage 1>
node -v                       # must be >= 22 for @google/genai 3 (nvm install 24 if not)
npm ci
npm run typecheck
npm test                      # unit tests
gcloud config set project <PROJECT_ID>
export GOOGLE_CLOUD_PROJECT_ID=<PROJECT_ID>
```

Cloud Shell uses your user credentials as ADC; your account needs `roles/aiplatform.user`.

## 2. Sample data

- 5–10 real player photos from live missions, downloaded into `scripts/results/experiment-input/` (git-ignored):
  ```bash
  mkdir -p scripts/results/experiment-input
  gcloud storage cp gs://city-alert-photos/originals/<file>.jpg scripts/results/experiment-input/
  ```
- `scripts/results/experiment-input/prompts.json` with the transformation prompts of the missions in use: `[{ "id": "...", "prompt": "..." }]`.

Photos stay in Cloud Shell; delete the folder after the review.

## 3. Experiment (TC-14, TC-9, Q3)

```bash
npx tsx scripts/experiment-image-models.js \
  --images scripts/results/experiment-input \
  --prompts scripts/results/experiment-input/prompts.json \
  --models gemini-2.5-flash-image,gemini-3.1-flash-lite-image \
  --levels 1,3,5,10 \
  --location global
# prints planned calls and estimated cost (upper bound $1.52 for 38 calls), re-run with --yes
# optional: --pause-seconds N (default 30) between batches, so one level's 429s don't spill into the next
```

Check `scripts/results/experiment-<timestamp>/summary.md`:
- success / 429 / other errors per model and level; exact error text of the 2nd parallel call (Q3);
- latency p50 / max;
- cost per image close to ~$0.034 (new) / ~$0.039 (old).

Open the images (Cloud Shell editor or download) and decide TC-9: new model equal or better? If not → stop here, stay on the old model, re-plan (e.g. `gemini-3.1-flash-image`).

Optional comparison of the old model on its current location: run again with `--models gemini-2.5-flash-image --location us-central1`.

## 4. Confirm price

Open https://cloud.google.com/vertex-ai/generative-ai/pricing and compare the Gemini 3.1 Flash Image and Flash-Lite Image rows with `MODEL_PRICING` in `src/services/imageTransformation.ts`. If it differs, fix the table before step 5.

## 5. Deploy (new model is the default — decision 2026-11-09)

- Code default: `gemini-3.1-flash-image` on `global` (Lite looked too simple; 3.1 Flash Image quality accepted, ~10 s per image).
- GitHub repository variables `TRANSFORM_MODEL` / `TRANSFORM_LOCATION`: **not set**.
- Push to `prod` (deploy workflow).
- Cloud Run logs: `Image transformation: model=gemini-3.1-flash-image, location=global`.
- Play a few tasks with a transformation; workspace → Transformations: job `completed`, `transformationUsage.model = gemini-3.1-flash-image`, `location = global`, cost ≈ $0.07; image looks right in the app.

## 6. Rollback to the old model if needed (TC-13)

- Set repository variables `TRANSFORM_MODEL=gemini-2.5-flash-image`, `TRANSFORM_LOCATION=us-central1`.
- Re-run the deploy workflow (`workflow_dispatch`).
- Logs: `model=gemini-2.5-flash-image, location=us-central1`; cost ≈ $0.039.
- Back to the new model: delete both variables and redeploy.

## 7. Observe

- One week: compare the number of `failed` transformations and 429 warnings in the logs with the week before.

Stage 1 is done when prod has run on the new model for a week without more failed transformations (spec §7 Stage 1 "Done").
