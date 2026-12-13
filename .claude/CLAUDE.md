# City Mission

Location-based city games: players walk a route and solve tasks (text, photo checked by AI, puzzles), alone or as competing teams (races). Brand **City Mission** (citymission.lt); the code is named **City Alert**. One developer.

This repo (`city-mission-hub`) holds the project docs, specs and this config. `citiy-alert-project/.claude` is a symlink to its `.claude/`, so sessions start in `citiy-alert-project/`.

## Repos (each its own git repo under `citiy-alert-project/`)

| Repo | What | Branch notes |
|------|------|--------------|
| `city-alert` | Mobile app: Expo 54 / React Native, Zustand, Google Maps (react-native-maps) | work on `prod2` |
| `city-alert-backend` | Express + PostgreSQL API on Cloud Run: games, races, photo validation (OpenAI / Gemini), payments | push to `prod` deploys |
| `city-alert-data` | Mission content: `v1/missions.json`, tasks, images, audio | the app reads branch `stage`: that is live content |
| `city-alert-web` | citymission.lt, Next.js static export, Cloudflare Pages | |
| `city-alert-workspace` | Admin workspace (Vite + React) | its API client defaults to **production** |
| `city-alert-manager` | Local Next.js tool for missions and photo transforms | |
| `city-alert-tools` | Content scripts (covers, image tools, git transfer) | |
| `city-mission-verslas` | Business documents (LT), own `CLAUDE.md` | |
| `city-alert-ai` | Old AI-Kit config, archive only (specs moved here 2026-12-03) | |

## Rules (every machine)

- **No `git commit` / `git push`.** The user does all git work. After a change, say which files changed.
- **Ask first**: new dependencies, database schema changes, larger architecture changes.
- Never `--no-verify`. No personal details (names, emails) in requests to outside services or in docs. Never put secret values in docs.

## Machine rules (default: restricted)

These apply on every machine unless `~/.claude/city-mission.local.md` (outside git, written by `./setup.sh open`, see [`machines/`](../machines/README.md)) says this machine is open; that file wins over this section.

- **No calls to our backend or GCP**: no curl / fetch to the Cloud Run URL, no `city-alert-backend/scripts` that hit it, no e2e against it, no `gcloud`, Vertex, GCS, Cloud Tasks. Write the script or command and say where to run it.
- **Tests only offline**: unit tests, and integration tests that call nothing outside the machine, always with the network block (`tools/block-net.cjs`) and loopback Postgres only. Recipe: [docs/testing.md](../docs/testing.md). Report what ran and that nothing outside was reached.
- **`city-alert-workspace`: never run it** (no dev server, preview, tests or browser checks): its API client defaults to production. Static `tsc` only.
- **`city-alert-web`**: a local build or dev server falls back to the production backend without `.env.local`; browser tests must block every request that is not the test server.
- **Never read or print `.env` files or credentials.**
- No `npm install` or other network setup unless the user says so.

@~/.claude/city-mission.local.md

## How to work

- Before recommending a change, trace it: callers, lifecycle (cold start, active game, offline), sizes or costs. Say what is verified and what is a guess.
- Findings from subagents are candidates; check them before they count.
- Localization: built for N languages (registry, fallback chain, `Intl`), no `lt` / `en` special cases.
- Prefer simple, readable code; follow the patterns already in the repo; fix root causes.
- Keep spec state current: when the user says something was committed, pushed, released or checked on a device, update that spec's `Status` line and §Built (`/sync-remote` asks about it after each push).

## Checking a change

| Repo | Commands | Known baseline |
|------|----------|----------------|
| `city-alert` | `npx vitest run`, `npx tsc --noEmit`, `npx eslint <files>` | tsc 106 errors: add none |
| `city-alert-backend` | `npm test`, `npm run typecheck`, `npm run test:integration` (local Postgres) | all pass (since 2026-12-08) |
| `city-alert-web` | `npx vitest run` | lint config broken |
| `city-alert-workspace` | `npx tsc --noEmit` | its API client defaults to production |

What may run on the current machine (network, databases, workspace) is decided by its rules above.

## Where things are

- [docs/](../docs/README.md): architecture, conventions (read before writing backend or app code), deployment, testing, how Claude sessions work here. Viewer: `npm run docs` in this repo → http://localhost:3000.
- [specs/](../specs/README.md): one folder per feature (`NNN-short-name`, next 022), state at the top of each main file. **Write new specs only here**, never in `city-alert-ai/specs` (archive). `/specify` writes one, `/verify` checks a change against rules, conventions and its spec.
