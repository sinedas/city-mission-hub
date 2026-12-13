# Testing

How to run the tests per repo. On a **restricted** machine (the default, [machines/](../machines/README.md)) only tests that call nothing outside it are run, always with the network block below; tests that need the backend, GCP or another remote service are written and handed over. On an open machine the network block is optional.

## Network block

On a restricted machine every Node test run loads [`tools/block-net.cjs`](../tools/block-net.cjs). Any connection or DNS lookup outside the machine throws `EBLOCKEDNET`; localhost, `127.x`, `::1`, the any-address `0.0.0.0` / `::` (a server binding locally) and Unix sockets pass, so a local Postgres works.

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

- `npm test` (Jest, ESM): unit tests, all pass (since 2026-12-08).
- `jest.config` has `resetMocks: true`: mock implementations are wiped before each test, so set them in `beforeEach`.
- External SDKs (`@google/genai`, Cloud Tasks, GCS, OpenAI) are always mocked.

### Integration tests against a local database (spec 023)

```bash
npm run test:integration                                   # all suites
npm run test:integration -- __tests__/integration/api/<suite>.test.js
```

- The script sets `DATABASE_URL` to the throw-away database **`city_alert_autotest`** (container `city-alert-postgres`, role `city_alert_tester`, password = role name), `PORT=0`, `NODE_ENV=test` and loads the backend's own copy of the network block (`__tests__/helpers/block-net.cjs`).
- `__tests__/integration/globalSetup.js` drops and recreates `city_alert_autotest` and applies every `docker/postgres-init/*.sql` in order before each run, so no migration is applied by hand. It refuses any other database name.
- **`city_alert_test` is the owner's own test data and `city_alert` the dev database: tests never use them.** `testDb.js` also refuses any database without `test` in its name.
- One-time setup per container: `ALTER ROLE city_alert_tester CREATEDB;`.
- Suites run one at a time (`maxWorkers: 1`) because they share the database and truncate it.
- GCS (`src/services/storage.js`) is mocked with `jest.unstable_mockModule` in suites that reach it; use plain functions, not `jest.fn()`, because of `resetMocks`.
- `testDb.js` `createTestGame` / `createTestRace` / `createTestJob` insert every field passed (UUID / 21-character ids by default).

## Web (`city-alert-web`)

- `npx vitest run`. A local build or dev server bakes `NEXT_PUBLIC_BACKEND_ORIGIN` from `.env.local`; without it the code falls back to the production backend. Pages that call the backend on load: `/kainos`, `/en/pricing`, `/montonio/success`. Browser tests must block every request that is not the test server.

## Workspace (`city-alert-workspace`)

- `npx tsc --noEmit` only. Its API client defaults to production, so nothing that runs the app.

## Not automated

- Device checks (maps, camera, memory) are listed in each spec under "Device check".
- No device E2E yet (platform audit 018, item 22).
