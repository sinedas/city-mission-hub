# Testing

How to run the tests per repo. On a **restricted** machine (the default, [machines/](../machines/README.md)) only tests that call nothing outside it are run, always with the network block below; tests that need the backend, GCP or another remote service are written and handed over. On an open machine the network block is optional.

## Network block

On a restricted machine every Node test run loads [`tools/block-net.cjs`](../tools/block-net.cjs). Any connection or DNS lookup outside the machine throws `EBLOCKEDNET`; localhost, `127.x`, `::1` and Unix sockets pass, so a local Postgres works.

```bash
NODE_OPTIONS="--require <workspace>/city-mission-hub/tools/block-net.cjs" npx jest <file>
```

Report what was run and that nothing outside was reached. A test that fails with `EBLOCKEDNET` is calling out: mock it, don't unblock it.

## Mobile app (`city-alert`)

- `npx vitest run [file]`: unit + integration, ~14 s for all.
- `npx tsc --noEmit`: baseline 106 errors (28 app, 78 tests); a change adds none.
- `npx eslint <changed files>`.
- Native code (`modules/`, native libraries) is not covered: needs a dev client build and a device check.

## Backend (`city-alert-backend`)

- `npm test` (Jest, ESM). Known failure: `archiveServiceReview.test.js` (`listArchivePhotos`).
- `jest.config` has `resetMocks: true`: mock implementations are wiped before each test, so set them in `beforeEach`.
- External SDKs (`@google/genai`, Cloud Tasks, GCS, OpenAI) are always mocked.
- Never run the whole integration folder: some suites (photo validation) may call out. One suite per Jest run.

### Integration tests against a local database

- Container `city-alert-postgres`, database **`city_alert_test`** (all `docker/postgres-init` migrations applied). Never the dev database `city_alert`: the helpers `TRUNCATE`.
- Login role `city_alert_tester` (password = role name, grants only on `city_alert_test`), so no password from `.env` is needed.
- Run with an explicit URL and port:

  ```bash
  DATABASE_URL=postgres://city_alert_tester:city_alert_tester@localhost:5432/city_alert_test \
  PORT=0 NODE_OPTIONS="--require <hub>/tools/block-net.cjs" npx jest __tests__/integration/api/<suite>.test.js
  ```

  `PORT=0`: `server.js` listens at import, so two suites in one run clash (`EADDRINUSE`).
- A new migration must be applied to `city_alert_test` by hand and the tester granted on new tables:

  ```bash
  docker exec -i city-alert-postgres psql -U city_alert_user -d city_alert_test < docker/postgres-init/<file>.sql
  ```
- `__tests__/helpers/testDb.js` default ids are not UUIDs: pass `id: randomUUID()`.

## Web (`city-alert-web`)

- `npx vitest run`. A local build or dev server bakes `NEXT_PUBLIC_BACKEND_ORIGIN` from `.env.local`; without it the code falls back to the production backend. Pages that call the backend on load: `/kainos`, `/en/pricing`, `/montonio/success`. Browser tests must block every request that is not the test server.

## Workspace (`city-alert-workspace`)

- `npx tsc --noEmit` only. Its API client defaults to production, so nothing that runs the app.

## Not automated

- Device checks (maps, camera, memory) are listed in each spec under "Device check".
- No device E2E yet (platform audit 018, item 22).
