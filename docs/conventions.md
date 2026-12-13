# Conventions

How the code is written today, as checked in the code on 2026-12-03. Follow what is there; where the code is mixed, the "new code" line says which way to go. File trees, versions and command lists are left out on purpose: read them from each repo (`package.json`, `README`).

## Backend (`city-alert-backend`)

**Language and layers.** Express, mixed TypeScript and JavaScript (`.ts` and `.js` side by side); new files in TypeScript. `routes/` → `controllers/` → `services/`; SQL with `pg` and parameterised `pool.query()`, no ORM. Business logic in services, not in SQL.

**API.** Everything under `/v1/<domain>`, mounted in `src/server.js`:

| Access | Routes |
|--------|--------|
| `X-API-Key` (+ JWT where the user matters) | `photo`, `archive`, `game`, `games`, `race`, `races`, `auth`, `user` |
| no API key | `/health`, `contacts`, `webhook` (RevenueCat, Montonio), `montonio`, `discounts` |
| IP whitelist (`allowed_ips`) + Basic Auth (`adminAuth.js`, applied inside `workspaceRoutes.js`; users in `admin_users`, bcrypt; `ADMIN_SKIP_IP_CHECK=1` skips the IP check) | `workspace` |

- The API key ships inside the app, so it is not a secret: it only keeps casual traffic out (see [architecture](architecture.md#known-structural-gaps)).
- User identity: JWT (`Authorization: Bearer`, 365 days, `JWT_EXPIRES_IN`). On game and race routes the JWT is optional and `X-User-Id` (device id) is still accepted as a legacy fallback (`utils/getUserId.ts`); new endpoints use JWT only.
- `/health` is outside `/v1`. `middleware/apiKeyAuth.js` is unused; the live API-key check is inline in `server.js`.
- CORS is set by hand per path in `server.js`: workspace origins for `/v1/workspace`, website origins (`citymission.lt`, `cityalert.lt`, localhost) for `contacts`, `montonio`, `discounts`. A new website-facing route needs its own entry there.
- Paysera routes are unmounted since 2026-08-25 (code and tables kept for old orders).

**Data access rules** (spec 011; the API key proves nothing, so every rule below is about *who* asks). New endpoints follow them; each has an integration test that fails if it breaks.

- **Ownership** = the JWT user linked to the game (`user_real_id`), or the device that started it (`X-User-Id` = `user_id`). `X-User-Id: unknown` never proves anything. Helpers: `isGameOwner()` in `gameController.ts`, `isViewersGame()` / `gameIdForViewer()` in `utils/publicGameId.ts`.
- **A game's own data** (photos, details) only for its owner; anyone else gets the same 404 as a missing game, so ids cannot be probed. (`GET /game/:id/photos`, test `securityHardening`.)
- **Never return other players' real game ids.** A real id is enough to call `end` / `task` / `state` for that game, which have no owner check. Lists of other players use `publicGameId()` (stable stand-in, `p_` + 24 hex); the caller's own game keeps its real id. Applies to mission leaderboard, history context, race leaderboard, race photos (test `gameIdExposure`). The workspace (admin) may show real ids.
- **Races with 7-character codes**: leaderboard and photos only for the creator and participants, otherwise 404 plus a WARN log line (endpoint, race id, identity flags, `X-App-Version`). 6-digit races stay open for old builds (test `raceCodeNewFormat`).
- **Race lookup by code** hides the race id once the race cannot be joined.
- **Ended games are final**: a repeated `end` answers 200 with the stored result and changes nothing; late photo points arrive through task events (test `gameEnd`).
- **Failed attempts are rate-limited per IP**, successes never count (players share IPs): race lookup 404 / 400, `RACE_LOOKUP_FAILED_LIMIT` (20 / min); workspace 401 / 403, `ADMIN_AUTH_FAILED_LIMIT` (10 / 15 min); 429 `RATE_LIMITED`. Middleware `middleware/failedAttemptLimits.ts`, memory store per instance (test `rateLimits`). No overall limit; AI cost is capped per day instead (`services/dailyUsageLimits.ts`).
- **Mock sign-in** (`/auth/mock`, Expo Go) only for device ids in `MOCK_AUTH_DEVICE_IDS`; empty refuses everyone; it never moves games or takes over the device's anonymous account.
- **Client IP** is `req.ip` (`trust proxy` 1, one hop: Cloud Run's front end); never read `X-Forwarded-For` or `cf-connecting-ip` directly.
- Still open: photo validation job status / result answer anyone with the job id (UUID; SEC-10, spec 011 stage 4).

**Errors.** Almost everywhere `{ error: { code, message, details? } }`, built with `createErrorResponse(code, message, details)` from `utils/requestValidators.ts` (game, photo, race, archive, discount, workspace) or written out the same way (auth, subscription, contacts, admin auth). Exceptions: the Montonio return endpoint (`{ error: 'TEXT' }`) and the global `errorHandler.js` (`{ error: name, message }`, message hidden outside development).

New code: `createErrorResponse` with an UPPER_SNAKE code (`INVALID_INPUT`, `UNAUTHORIZED`, `INVALID_TOKEN`, `FORBIDDEN`, `NOT_FOUND`, `RATE_LIMITED`, `SERVER_ERROR`). Don't change an existing response shape: old app builds read it.

**Logging.** `getLogger('module')` from `utils/logger.ts` and plain `console.*` are about even (some 22 files each, several use both). New code: `getLogger`. Never log tokens, keys or personal data.

**Database.**
- Migrations: `docker/postgres-init/NN-name.sql`, numbered in order, applied by hand to Cloud SQL **before** the deploy that needs them; no tracking table, so the files say nothing about what prod has. Schema changes: ask first. (2026-12-08: 01–31 committed and applied on prod.) Integration tests build a throw-away database from all of them on every run, so a broken migration fails the tests.
- Pool: `src/db/connection.js`, max 15 per instance (2 instances → 30; Cloud SQL tier `db-g1-small` per the code comment, not set in any config).
- Test accounts: `auth_users.is_test` keeps internal accounts out of leaderboards.

**Limits and config.** Tunable numbers come from environment variables with a default in code (photo retention 7 days, daily AI caps, leaderboard minimum, transformation targets). Names and where they are set: deployment workflow `.github/workflows/deploy-prod.yml`; values never in docs.

**Tests.** Jest: `__tests__/unit` (`npm test`), `__tests__/integration` (`npm run test:integration`, local Postgres, recipe in [testing](testing.md)). Both run in `deploy-prod.yml` before the deploy and a failure stops it (spec 023, 2026-12-08). Coverage thresholds are 0. Shell e2e scripts in `scripts/` run against a deployed backend after the deploy (not from a restricted machine).

## Mobile app (`city-alert`)

- Expo Router pages in `app/`, components in `components/`, logic in `services/` and `hooks/`, path alias `@/*`, TypeScript `strict`.
- State: Zustand stores in `store/`, persisted to AsyncStorage. `useGameStore.ts` is the big one (~90 KB, `create<any>`); put new state in a smaller store or a service when it does not belong to the running game.
- Logging: `getLogger('Module')` from `utils/logger.ts`.
- Languages: registry in `i18n/languages.ts`, texts in `i18n/locales/`; mission content carries its own translations. Built for N languages: no `lt` / `en` special cases ([CLAUDE.md](../.claude/CLAUDE.md)).
- Text sizes: `TextStyles` tokens, not raw font sizes.
- Tests: Vitest in `__tests__/` (`unit/`, `integration/`, `data/`); tests that call outside services are behind env flags (`RUN_AI_INTEGRATION_TESTS`, `RUN_REMOTE_IMAGE_TESTS`).
- Old builds stay in use for months: anything read from `url.json`, mission JSON or the API must keep working for them (new task types are skipped by old builds on purpose).

## Website (`city-alert-web`)

- Next.js static export, Tailwind.
- User-visible text only in `src/i18n/messages/<lang>.ts` (lt, en, pl, ru), parity enforced by the `Messages` type; per-language links in `src/i18n/navigation.ts`, route pairs in `src/i18n/routeMap.ts`.
- Tests: Vitest. Lint config is broken.

## Workspace and manager

- `city-alert-workspace`: Vite + React, TanStack Query, React Router. Its API client defaults to production: never run it from a restricted machine.
- `city-alert-manager`: local Next.js server reading the sibling repos; not deployed.

## Everywhere

- Simple and readable over clever; follow the pattern already in the file; fix root causes, don't disable things.
- Components and screens `PascalCase.tsx`; services, hooks, utils `camelCase.ts`.
- Comments say why, not what.
- No credentials in code or git; no personal names in docs.
