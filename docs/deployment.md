# Deployment

How each part reaches users, as read from the workflows and config on 2026-12-03. One environment for everything: the backend, the database and the content branch are shared by every app build (see [architecture](architecture.md#known-structural-gaps)). Variable values never go here.

| Part | Trigger | Where | Gate before it goes live |
|------|---------|-------|--------------------------|
| Backend | push to `prod` (or manual run) | Cloud Run `city-alert-backend`, `europe-central2` | unit + integration tests before deploy (a failure stops it), `tsc --noEmit` |
| Database | by hand | Cloud SQL `city-alert-db`, PostgreSQL 15 | none |
| App, store build | push to `prod` / `prod2` (or manual run) | EAS Build; App Store submit only on a manual iOS production run, Android uploaded by hand | Vitest (without `*Validation.test.ts`) |
| App, OTA update | by hand: `eas update --branch production` | EAS Update | none |
| Content | push to `stage` of `city-alert-data` | Cloudflare Pages `city-alert-data.pages.dev` (`v1/`, incl. `v1/url.json`) + raw GitHub (root `url.json`) | see below |
| Website | push to `main` of `city-alert-web` | Cloudflare Pages `city-alert-web` | build only (`ci.yml` runs tsc and Vitest separately, not blocking) |
| Workspace | push to `main` of `city-alert-workspace` | Cloudflare Pages `city-alert-workspace` | build (`tsc -b`) only |
| Manager | not deployed | local | |

## Backend

`.github/workflows/deploy-prod.yml`:
0. Job `test` (spec 023): throw-away Postgres service in the runner, `npm test`, `npm run test:integration` (network block, placeholder `OPENAI_API_KEY` / `GOOGLE_CLOUD_PROJECT_ID`, no secrets). The deploy job waits for it; a failing test stops the deploy. Manual run input `skip_tests` deploys without it (emergency only).
1. `npm ci`, `tsc --noEmit`.
2. Image built with Cloud Build (`gcr.io/<project>/city-alert-backend`), Node 24.
3. Checks that the GitHub variables and Secret Manager secrets it needs exist and stops (`exit 1`) if one is missing: Montonio, SMTP, and still Paysera (`PAYSERA_PROJECT_ID`, `BACKEND_PUBLIC_URL`, `PAYSERA_PROJECT_PASSWORD`) although Paysera is switched off. Deleting those breaks the deploy until the check is removed.
4. `gcloud run deploy`: `--allow-unauthenticated`, min 1 / max 2 instances, 1 CPU, 1 GiB, concurrency 80, timeout 300 s, VPC connector, Cloud SQL `city-alert-db` attached. Plain settings via `--set-env-vars` (some from GitHub variables), secrets via `--set-secrets … :latest`.
5. Health check on `/health`, then the e2e job against the new URL (skippable on a manual run). The e2e job runs after the deploy, so a failure does not stop it.

**Before a deploy that needs a migration**: apply the `docker/postgres-init/NN-*.sql` file to Cloud SQL first; the code assumes the schema is already there.

**Rollback**: Cloud Run console → previous revision → send 100 % traffic; or push the previous commit to `prod`. A migration is not rolled back by this.

## App

- **Profiles** (`eas.json`): `development` (dev client, internal, channel `development`), `staging` (internal APK, channel `staging`), `production` (channel `production`, store submit). Each sets `EXPO_PUBLIC_*` variables (environment name, Google client id, Sentry and PostHog switches and keys).
- **CI** (`.github/workflows/build-mobile.yml`): `dev` → tests only; `test` / `stage` → staging build; `prod` / `prod2` → production build (iOS + Android); `reactmap` → development client; pull requests → tests. Tests run first, the EAS build only after they pass. `eas submit` runs only on a manual run with profile `production` and platform `ios`; a push never submits.
- **OTA**: `runtimeVersion` policy `nativeVersion`, so an update reaches only builds with the same native version; checked on app start (`ON_LOAD`). Commands in `city-alert/docs/NOTES.md`.
- **Minimum / recommended version**: `appUpdate` in `v1/url.json` (content repo), no app release needed to change it.

## Content

- The app reads `v1/url.json` from Cloudflare Pages, with the root `url.json` on raw GitHub `stage` as fallback (spec 029); builds before 029 read only GitHub. GitHub is live at once after a push, Pages about a minute later, together with the content it describes.
- Missions, tasks and media come from Cloudflare Pages, connected to the repo by Cloudflare's own Git integration (no deploy workflow in the repo), published about a minute after the push (observed 2026-11-06, not in config).
- `validate-stage.yml` runs the content tests on push to `stage`, but it does not stop the Pages deploy. Spec 008 asked for failing tests to block the publish; whether the Pages build command does that is set in the Cloudflare dashboard and not visible in the repo.
- Media is only added, not deleted: old app builds still point at old paths.
- **Rollback**: revert the commit on `stage` and push.

## Website and workspace

- Both: GitHub Actions on push to `main` → `npm run build` → `wrangler pages deploy`.
- Website build variables come from GitHub variables (GA4 and PostHog ids). Without `.env.local` a local build talks to the production backend.
- Workspace: the production API URL is set in the workflow and is also the client default.
- **Rollback**: Cloudflare Pages → Deployments → roll back to an earlier one.
