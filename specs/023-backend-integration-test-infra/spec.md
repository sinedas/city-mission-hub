# Backend integration test infrastructure

**Created**: 2026-12-08
**Status**: Done 2026-12-08 — all stages pushed to `prod`; the `test` job (unit + integration) passed in GitHub Actions before the deploy, e2e green
**Priority**: High: the last 011 security fixes (25, 26, 5) should be built test-first, and today the integration tests run only by hand against a database that also holds the owner's own test data
**Input**: "make the backend integration tests run with one command, applying the needed SQL changes themselves, in a separate database (keep `city_alert_test` and its data); later run them in GitHub Actions before deploy (option b); also cover what is missing for 011 and then close the last security gaps"

## 1. Goal

One command (`npm run test:integration`) builds a fresh test database from the repo's migrations and runs every integration suite against it, with no manual `psql` and no risk to other databases. The same setup later runs in `deploy-prod.yml` so a push to `prod` with broken tests does not deploy. Then the 011 tests that are missing or outdated get written, and the remaining 011 security items are built test-first on this base.

## 2. What exists today (checked in code)

- Integration suites: 8 files in `city-alert-backend/__tests__/integration/api/` (`archiveIsolation`, `health`, `missionLeaderboard`, `payseraWebhook`, `photoValidation`, `raceCodeNewFormat`, `securityHardening`, `workspaceFeedbackMail`). They call the Express app in-process with `supertest` and use a real Postgres through `src/db/connection.js:9` (`DATABASE_URL`).
- Run by hand only, per `city-mission-hub/docs/testing.md:29-45`: container `city-alert-postgres`, database `city_alert_test`, role `city_alert_tester`, one suite per Jest run, new migrations applied by hand with `docker exec … psql`.
- Local `city_alert_test` is behind the repo: `races.race_code` is still `VARCHAR(6)` (checked 2026-12-08), so migration 31 is missing there; 29 / 30 probably too (not checked).
- `__tests__/helpers/testDb.js`: `cleanupTestDb()` truncates `game_tasks`, `jobs`, `games`, `races` after each test, so any run wipes those tables in `city_alert_test`, where the owner keeps their own test data. `setupTestDb()` refuses only when the name lacks `test` **and** `NODE_ENV=production`, so a wrong `DATABASE_URL` to the dev database `city_alert` would be truncated.
- `src/server.js:207` calls `app.listen()` at import, default port 8080 (`:25`); two suites in one process clash unless `PORT=0` (docs/testing.md).
- `package.json:22` `test:integration` runs the whole folder with no database URL, port or network block. `jest.config.js` has no `globalSetup`; `testMatch` covers unit and integration alike.
- Network block `city-mission-hub/tools/block-net.cjs` (37 lines) lives in the hub repo, not in the backend, so CI cannot load it.
- Migrations `docker/postgres-init/01…31-*.sql`: plain SQL, no `GRANT`, `OWNER`, role or extension statements (grep 2026-12-08), so they can run as the DB owner on an empty database. Not yet tried from scratch outside the docker entrypoint.
- CI: `.github/workflows/deploy-prod.yml` runs `npm ci` and `tsc --noEmit` (`:42`, `:45`), builds and deploys, then `e2e-tests.yml` runs shell scripts against the deployed service (`:216-220`). No unit or integration tests run in CI.
- Unit baseline: 1 known failure, `__tests__/unit/services/archiveServiceReview.test.js`.

011 coverage (details in `011-security-hardening-race-code/backlog.md`):

| 011 item | Integration test today |
|---|---|
| 1–4 | `securityHardening.test.js` |
| 19, 21 (app create), 22 (lookup), 23 (access) | `raceCodeNewFormat.test.js` |
| 21 Paysera | `payseraWebhook.test.js` is `describe.skip` (Paysera disconnected 2026-08-25, `src/server.js:15`); its 6-digit check does not run |
| 21 Montonio | none (unit only); webhook is JWT-verified with `MONTONIO_SECRET_KEY` (`src/services/montonioService.ts:95`) |
| 22 join | none for lower case / separators |
| 23 WARN log on refusal | not asserted (`src/controllers/raceController.ts:258-264`) |
| 5b validation limit | unit only; `initValidation()` checks the limit before the signed upload URL (`src/controllers/photoController.ts:45` vs `:63`), so a 429 test touches no GCS; the alert mail is in a `try/catch` (`src/services/dailyUsageLimits.ts:109-110`) |

## 3. Changes

### Stage 1: local infrastructure (backend)

- **New database `city_alert_autotest`** in the same container. `city_alert_test` and `city_alert` are never touched.
- **`__tests__/integration/globalSetup.js`** (Jest `globalSetup`, integration only):
  1. Reads `DATABASE_URL`; refuses unless the database name is exactly `city_alert_autotest`.
  2. Connects to the `postgres` maintenance database on the same server, `DROP DATABASE IF EXISTS city_alert_autotest WITH (FORCE)`, `CREATE DATABASE city_alert_autotest`.
  3. Applies every `docker/postgres-init/*.sql` in filename order through `pg` (one `query()` per file; already a dependency). Stops with the file name on the first error.
- **`jest.integration.config.js`**: extends `jest.config.js`, `testMatch` only `__tests__/integration/**`, `globalSetup` above, `maxWorkers: 1` (suites share one database and truncate it).
- **`package.json`**: `test:integration` uses that config and always sets `DATABASE_URL=postgres://city_alert_tester:city_alert_tester@localhost:5432/city_alert_autotest`, `PORT=0`, `NODE_ENV=test`, and `NODE_OPTIONS=--require ./__tests__/helpers/block-net.cjs`. `test` (unit) unchanged.
- **`__tests__/helpers/block-net.cjs`**: copy of the hub file; the hub copy stays for the app and web repos.
- **`testDb.js` guard**: `setupTestDb()` refuses whenever the database name does not contain `test`, regardless of `NODE_ENV`.
- **One-time manual step** (owner, local container): `ALTER ROLE city_alert_tester CREATEDB;`
- **`docs/testing.md`**: replace the manual migration recipe with `npm run test:integration [suite]`; `city_alert_test` is the owner's data and is not used by tests.

### Stage 2: make every suite pass

- Run all 8 suites in one run; fix or explain each failure. Done 2026-12-08, see §8. `payseraWebhook` stays skipped: Paysera is disconnected.

### Stage 3: missing 011 tests

- Montonio webhook (signed with a test `MONTONIO_SECRET_KEY`): paid order creates a race with a 7-character code; voucher mail fails closed under the network block without failing the request.
- Join: `POST /v1/race/:code/join` with a lower-case, separated 7-character code joins the race.
- 011 item 23: refused leaderboard / photos request writes the WARN line with endpoint, race id, identity flags and `X-App-Version`.
- 011 item 5b: `POST /photo/init` with `VALIDATION_DAILY_LIMIT=2` and two `jobs` rows today returns 429 `DAILY_LIMIT_REACHED`.

### Stage 4: CI before deploy (option b)

- `deploy-prod.yml`: new `test` job before `deploy` (`deploy` gets `needs: test`): `services: postgres` (`postgres:15-alpine`, superuser `city_alert_tester`), `npm ci`, `npm test`, `npm run test:integration`. No real secrets: the code falls back to dev defaults (`X_API_KEY`, `JWT_SECRET`), suites set their own test values (Montonio, mock auth), and only two placeholders are needed because clients are built at import (`OPENAI_API_KEY`, `GOOGLE_CLOUD_PROJECT_ID`).
- Before this: fix or skip `archiveServiceReview`, otherwise every deploy is blocked. Fixed 2026-12-08 (§8).
- `workflow_dispatch` input to skip tests in an emergency, like the existing `skip_e2e_tests`.

### Afterwards: remaining 011 security items (stay in spec 011)

Built test-first on this base, in this order: 26 (hide other players' real game IDs: mission leaderboard, history context, race leaderboard, race photos), 25 (game end does not change an ended game), 5 (rate limiting of failed lookups), 35 (delete `src/services/raceService.ts.rej`). Requirements and decisions are in `011-security-hardening-race-code/spec.md` FR-C07, FR-C09, FR-B07 and its backlog; this spec does not repeat them.

## 4. Tests

- Stage 1 check: `npm run test:integration` from a clean container creates `city_alert_autotest`, applies 01–31, runs; `city_alert_test` row counts in `games` / `races` are the same before and after.
- Guard: with `DATABASE_URL` pointing at `city_alert_test` or `city_alert`, globalSetup refuses before any statement.
- Network: the run loads `block-net`; any call outside the machine fails the test that made it.
- Stage 3 tests as listed above. Stage 4: first CI run on a branch push (the owner pushes).

## 5. Decisions

- 2026-12-08: the development machine is restricted — no calls outside it. Every run here uses only the local docker Postgres and loads `block-net`; no `npm install` (nothing new is needed); Stage 4 is only written here and runs on GitHub after the owner's push.
- 2026-12-08: separate throw-away database `city_alert_autotest`, rebuilt from all migrations on every run; `city_alert_test` keeps the owner's data and is no longer used by tests — no manual migration step, never out of date.
- 2026-12-08: rebuild from scratch instead of tracking applied migrations — the database is disposable, so there is nothing to track.
- 2026-12-08: CI runs the tests before deploy (option b), not as a separate non-blocking workflow.
- 2026-12-08: no new dependency (`pg`, `jest`, `supertest` already present).
- 2026-12-08 (assumption): suites run one at a time in a single Jest process (`maxWorkers: 1`); parallel runs would need one database per worker, not worth it for 8 suites.
- 2026-12-08: the remaining security fixes stay specified in 011; this spec only orders them after the infrastructure.

## 6. Considered and not pursued

- Reset the `public` schema inside `city_alert_test` — would delete the owner's test data.
- Migration tracking table (apply only new files) — more code, and prod migrations are applied by hand anyway.
- Testcontainers / a second docker-compose service — new dependency or more moving parts for the same result.
- A non-blocking CI workflow on every push — chosen against: the point is that broken tests stop a deploy.

## 7. Open questions

- `archiveIsolation` failed once in 7 runs (`archive status` 404, passed on every rerun); likely a background validation from an earlier test. Watch it; fix if it repeats (agent).

## 8. Built

**2026-12-08, Stages 1–2** (uncommitted):

`city-alert-backend`:
- `__tests__/integration/globalSetup.js` (new): recreates `city_alert_autotest`, applies all migrations; refuses any other database.
- `jest.integration.config.js` (new): integration only, `globalSetup`, `maxWorkers: 1`.
- `package.json`: `test:integration` sets `DATABASE_URL` (autotest), `PORT=0`, `NODE_ENV=test`, network block.
- `__tests__/helpers/block-net.cjs` (new, copy of the hub file).
- `__tests__/helpers/testDb.js`: guard refuses any non-test database; `createTestGame` / `createTestRace` / `createTestJob` insert every field passed (before, overrides such as `race_id`, `result_json` were silently dropped) with UUID / 21-character ids; `closeTestDb()` safe to call twice.
- `__tests__/integration/api/photoValidation.test.js`: GCS mocked; failed-job tests use `error_json`.
- `__tests__/integration/api/archiveIsolation.test.js`: GCS mocked; API key on race photos, owner header on game photos (011 FR-B02); `game_tasks.status` set; pool closed once. **The race-photo privacy check was vacuous** (race photos carry no job id, so "archive id not in list" always passed); it now checks file names in `photoUrl`. Verified by removing `AND j.job_type != 'archive'` from `raceService.ts` for one run: both race-photo tests failed; source restored (`git diff src/services/raceService.ts` empty).
- **Production fix** `src/controllers/photoController.ts` `getStatus()` / `getResult()` + `JobRecord` in `src/services/jobService.ts`: read the failure reason from `jobs.error_json.message`; `error_message` is not a column, so the reason was never returned. No player impact: the app fails over on `failed` regardless (`city-alert/hooks/usePhotoValidationPolling.ts:121`).

`city-mission-hub`:
- `tools/block-net.cjs`: `0.0.0.0` and `::` allowed (`server.js` binds `0.0.0.0`; `listen()` looks it up).
- `docs/testing.md`: new integration recipe.

Tests run 2026-12-08, all with the network block, local Postgres only, nothing outside reached:
- `npm run test:integration`: 7 suites passed, 1 skipped (Paysera); 95 passed, 8 skipped. Migrations 01–31 apply cleanly on an empty database.
- `npm test` (unit): 520 passed, 1 failed = known `archiveServiceReview`.
- `npm run typecheck`: clean.

**2026-12-08, Stage 3** (uncommitted), `city-alert-backend`:
- `__tests__/integration/api/montonioWebhook.test.js` (new): paid order → race with a 7-character code, `source = 'montonio'`; repeated webhook keeps one race; token signed with another key → 401, no race. Mail (`nodemailer`) and PostHog mocked.
- `__tests__/integration/api/raceCodeNewFormat.test.js`: join with `12a-34b5` joins the race `12A34B5`; refused leaderboard / photos request writes the WARN line with race id, identity flags, `X-App-Version` and endpoint (011 item 23).
- `__tests__/integration/api/photoValidation.test.js`: `VALIDATION_DAILY_LIMIT=2` with two validation jobs today → `POST /photo/validate/init` 429 `DAILY_LIMIT_REACHED`, no job created (011 item 5b); `nodemailer` mocked for the alert mail.

Run 2026-12-08 (network block, local Postgres only): `npm run test:integration` 8 suites passed, 1 skipped; 102 passed, 8 skipped.

**2026-12-08, before Stage 4**: `archiveServiceReview` fixed. `listArchivePhotos()` (`src/services/archiveService.ts`) pushed `limit` / `offset` into the array it had already passed to the count query; Jest keeps a reference, so the test saw the count query called with 3 values. At runtime the count query had finished first, so production was not affected. The page query now gets its own array. `npm test`: 521 passed, 0 failed; `npm run typecheck` clean.

**2026-12-08, Stage 4** (uncommitted), `city-alert-backend/.github/workflows/deploy-prod.yml`:
- New job `test`: Postgres 15 service (login `city_alert_tester`), Node 24, `npm ci`, `npm test`, `npm run test:integration` with placeholder `OPENAI_API_KEY` and `GOOGLE_CLOUD_PROJECT_ID`.
- `deploy` has `needs: test` and runs only when `test` succeeded or was skipped on purpose; new manual input `skip_tests` (emergency). `e2e-tests` unchanged (after deploy).
- Checked locally in a copy of the repo without ignored files (no `.env`, no `credentials/`), as the runner sees it: unit 521 passed; integration 102 passed, 8 skipped, network block on. Without the two placeholders 8 of 9 suites failed to start (OpenAI and Vertex AI clients built at import). YAML parsed with `js-yaml`: jobs `test` → `deploy` → `e2e-tests`.
- `city-mission-hub/docs/deployment.md` updated.

**2026-12-08, live**: pushed to `prod` by the owner; the GitHub Actions `test` job passed (unit + integration), deploy ran, e2e green.

Left: the rare `archiveIsolation` 404 (1 in 7 local runs, see §7) — watch whether it shows up in CI.
