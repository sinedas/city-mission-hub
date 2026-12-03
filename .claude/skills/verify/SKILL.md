---
name: verify
description: Check a finished change before the user commits it — rules from CLAUDE.md, docs/conventions.md, the feature's spec, and the repo's checks against their known baseline. Read-only unless asked to fix. Use when the user asks to verify, review or check a change ("patikrink pakeitimus", "ar viskas gerai"), or types /verify [repo] [spec] (/n-401-verify in the old kit).
---

# Verify

## Scope

- Repo: from the request or the files changed in this conversation. Default: uncommitted changes (`git -C <repo> diff HEAD` plus untracked files from `git status --short`). Other scopes (a branch, a path) only when the user names them.
- Spec: from the request, or the spec this conversation worked on (`city-mission-hub/specs/…`). None is fine.

## Checks

1. **Checks with no model.** Run the repo's commands from the "Checking a change" table in `CLAUDE.md` and compare with the known baseline (e.g. app `tsc` 106 errors: the change must add none; backend 1 known failing test). Tests run offline only, with the network block (`docs/testing.md`). Never run `city-alert-workspace` (static `tsc` only). Report the exact numbers and that nothing outside was reached.
2. **Rules** (`CLAUDE.md`):
   - no secrets, `.env` content or personal details in the diff;
   - new dependencies, schema changes (new `docker/postgres-init/NN-*.sql`) or larger architecture changes were asked for;
   - localization for N languages: no `lt` / `en` special cases, texts through the registry;
   - nothing calls our backend or GCP from tests or scripts meant to run here.
3. **Conventions** (`docs/conventions.md`): error shape (`createErrorResponse`), `getLogger`, existing response shapes unchanged, CORS entry for a new website route, old app builds still work with changed `url.json`, mission JSON or API.
4. **Spec**: every item in its Changes section is either done or listed as not done; tests the spec asks for exist; `Status` and `Built` match what is now true. Update them only if the user agrees.
5. **The change itself**: read the diff for bugs: wrong conditions, missing awaits, unhandled errors, offline / cold-start paths, leftover debug code, `.rej` / `.orig` files.
6. **Second opinion (larger changes only)**: an agent (Sonnet) gets the diff and the spec path, not these conclusions, and looks for bugs. Its findings are candidates: check each one in the code before reporting it.

## Report

Short, in this order: checks run (command → result vs baseline); problems that must be fixed, each with `file:line` and why; smaller remarks; spec items not done; files changed. Say what was verified and what is a guess. Fix nothing and commit nothing unless the user asks.
