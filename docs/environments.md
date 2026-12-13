# Environments and settings

Which setting lives where, read from the workflows and code on 2026-12-03. **Names only, never values.** There is one environment: the store app, development builds, the website and the workspace all use the same backend, database and content branch.

| Where | Set by | What lives there |
|-------|--------|------------------|
| Cloud Run env vars | `deploy-prod.yml` `--set-env-vars`, some from GitHub variables | backend settings that are not secret |
| Secret Manager | `gcloud secrets …` by hand (not CI); Cloud Run reads `:latest` | backend secrets |
| GitHub variables / secrets | repo settings | CI only: deploy credentials, values passed into a build or deploy |
| EAS (`eas.json` `env` + expo.dev environment variables) | `eas.json` in git; sensitive ones on expo.dev | app build-time settings (`EXPO_PUBLIC_*`, Maps keys) |
| `v1/url.json` (content repo, branch `stage`; root `url.json` is a generated copy) | git push | app run-time switches, live at once for every installed app |
| `.env` / `.env.local` | each machine, not in git | local runs; never read by Claude |

## Backend (`city-alert-backend`)

**Cloud Run env vars** (`deploy-prod.yml`):
- Platform: `GOOGLE_CLOUD_PROJECT_ID`, `GCS_BUCKET_NAME`, `IMAGE_VALIDATION` (which photo-check provider is first), `JWT_EXPIRES_IN`, `APPLE_EXPO_GO_BUNDLE_ID`.
- Image transformation: `TRANSFORM_TARGETS`, `VERTEX_AI_MAX_CONCURRENT` (GitHub variables).
- Daily AI caps: `TRANSFORM_DAILY_WARNING`, `TRANSFORM_DAILY_LIMIT`, `VALIDATION_DAILY_LIMIT` (GitHub variables), `DAILY_LIMIT_ALERT_MAIL_TO`.
- Mail: `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`, `SMTP_USER`, `CONTACT_MAIL_FROM`, `CONTACT_MAIL_TO`, `TICKET_NOTIFY_MAIL_TO`.
- Montonio: `MONTONIO_ACCESS_KEY`, `MONTONIO_API_BASE_URL` (GitHub variables), `MONTONIO_RETURN_URL`, `MONTONIO_CANCEL_URL`, `MONTONIO_RETURN_URL_EN`, `MONTONIO_CANCEL_URL_EN`, `MONTONIO_NOTIFICATION_URL` (built from `WEB_PUBLIC_URL` / `BACKEND_PUBLIC_URL`).
- Paysera (switched off 2026-08-25, still passed and still required by the workflow): `PAYSERA_PROJECT_ID`, `PAYSERA_ACCEPT_URL`, `PAYSERA_CANCEL_URL`, `PAYSERA_CALLBACK_URL`, `PAYSERA_TEST_MODE`.

**Secret Manager** (`--set-secrets`): `DATABASE_URL`, `X_API_KEY`, `OPENAI_API_KEY`, `JWT_SECRET`, `GOOGLE_CLIENT_ID`, `REVENUECAT_WEBHOOK_SECRET`, `SMTP_PASS`, `MONTONIO_SECRET_KEY`, `PAYSERA_PROJECT_PASSWORD`.

**Read by the code but not set in the deploy** (the code default applies in production): `PHOTO_RETENTION_DAYS` (7), `ARCHIVE_PHOTO_RETENTION_DAYS`, `MIN_LEADERBOARD_POINTS` (10), `OPENAI_MODEL`, `GEMINI_MODEL`, `VERTEX_AI_LOCATION`, `LOG_LEVEL`, `POSTHOG_*` (server-side analytics), `TICKET_MAIL_*`, `WORKSPACE_FRONTEND_URL`, `PUBLIC_WEBSITE_ORIGIN`, `ADMIN_SKIP_IP_CHECK`, `MOCK_AUTH_DEVICE_IDS`, `UPLOAD_GSTORE_MOCK`. Changing one in production means adding it to the workflow first.

**GitHub** (backend repo): secrets `GCP_PROJECT_ID`, `GCP_SA_KEY` (deploy), `X_API_KEY`, `TEST_AUTH_TOKEN`, `E2E_REVENUECAT_WEBHOOK_SECRET` (e2e job); variables listed above plus `BACKEND_PUBLIC_URL`, `WEB_PUBLIC_URL`.

## App (`city-alert`)

- **`eas.json`, per profile** (`development`, `staging`, `production`): `EXPO_PUBLIC_ENV`, `EXPO_PUBLIC_GOOGLE_CLIENT_ID`, `EXPO_PUBLIC_SENTRY_ENABLED`, `EXPO_PUBLIC_POSTHOG_ENABLED`, `EXPO_PUBLIC_POSTHOG_KEY`, `EXPO_PUBLIC_POSTHOG_HOST`.
- **Not in `eas.json`** (expo.dev environment variables or local `.env`; not visible from the repo): `EXPO_PUBLIC_SENTRY_DSN`, `EXPO_PUBLIC_REVENUECAT_IOS_API_KEY`, `EXPO_PUBLIC_REVENUECAT_ANDROID_API_KEY`, `GOOGLE_MAPS_API_KEY_ANDROID`, `GOOGLE_MAPS_API_KEY_IOS` (read in `app.config.js`; a missing key does not fail the build, the map then crashes), `SENTRY_AUTH_TOKEN` (source maps upload).
- **Dev only**: `EXPO_PUBLIC_MOCK_PHOTO_UPLOAD`.
- **GitHub**: secret `EXPO_TOKEN` (CI builds).
- `EXPO_PUBLIC_*` values are compiled into the app: they are public, never put a secret there.

**`url.json`** (content repo, `stage`). Edit `v1/url.json` only; `node scripts/mission-hashes.js` copies it to the root `url.json` and pre-commit refuses differing copies (spec 029). Builds with spec 029 read the Pages copy first, the GitHub root copy as fallback; older builds only the GitHub one. Read by the app at start: `baseUrl`, `mediaBaseUrl` (Cloudflare Pages), `apiEnabled`, `apiUrl` (backend), `remoteMissionList`, `remoteMissionHashes` (per mission file, written by `node scripts/mission-hashes.js`, checked by pre-commit; a mission listed here is remote for builds with spec 028), `remoteMissions` and `remoteMissionVersions` (read only by builds before spec 028; the script sets a changed mission's tag to `2.0.0`), `remoteCollections`, `tileProvider`, `appUpdate` (`ios`, `android`, `highlights`: minimum / recommended build and what's new). Old builds read it too: only add fields, don't rename.

## Website (`city-alert-web`)

- Build-time, from GitHub variables in `deploy.yml`: `NEXT_PUBLIC_GA_MEASUREMENT_ID`, `NEXT_PUBLIC_POSTHOG_KEY`, `NEXT_PUBLIC_POSTHOG_HOST`.
- `NEXT_PUBLIC_BACKEND_ORIGIN`: not set in the deploy, so production uses the code default (the production backend). Locally it comes from `.env.local`; without that file a local build or dev server also talks to production.
- `NEXT_PUBLIC_TRACK_LINKS`: optional.
- GitHub secrets: `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID` (deploy), `BACKEND_REPO_TOKEN` (CI price-parity check against the backend; skipped with a warning without it).

## Workspace (`city-alert-workspace`)

- `VITE_API_URL`: set in `deploy.yml` to the production backend; the client default in `src/lib/api.ts` is production too, which is why it never runs on a restricted machine.
- GitHub secrets: `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`.

## Content (`city-alert-data`)

- GitHub secrets for the failure mail of `validate-stage.yml`: `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `NOTIFY_MAIL_TO`.
- Cloudflare Pages project settings (build command, production branch `stage`) live in the Cloudflare dashboard, not in the repo.
