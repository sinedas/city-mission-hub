---
name: specify
description: Write a new feature spec (or update an existing one) in city-mission-hub/specs from the user's description, checked against the code. Use when the user asks for a spec, a plan written down, or "aprašyk / parašyk specifikaciją", or types /specify <description> (/n-104-specify in the old kit).
---

# Specify

Specs live only in `city-mission-hub/specs/NNN-short-name/` (index: `specs/README.md`). The old `city-alert-ai/specs` is an archive: never write there.

## Steps

1. **New or existing.** If the request is about a feature that already has a spec (check `specs/README.md`), update that one instead of starting a new number.
2. **Number and folder.** Next number = highest `specs/NNN-*` + 1. Folder name: number + 2–5 word kebab slug in English. No git branch.
3. **Trace before writing.** Read the code the feature touches (callers, data flow, lifecycle: cold start, active game, offline, old builds; sizes and costs). Use `docs/architecture.md`, `docs/conventions.md`, `docs/deployment.md` and related specs. Calls to our backend or GCP are not allowed on a restricted machine: write what would need checking instead.
4. **Ask only what blocks the design.** Questions whose answer changes what gets built (scope, who sees it, money, privacy, old builds). Give a recommended answer with each. Everything else: pick a sensible default and write it under Decisions as an assumption. No fixed question rounds.
5. **Write** `spec.md` from [template.md](template.md). Keep the section order; drop a section that has nothing in it. Plain English, short, no filler. Facts in §2 carry `file:line`; say what is verified and what is a guess. Other files (research, backlog, simulation) go in the same folder only when needed.
6. **Index.** Add a row to `specs/README.md` and bump "the next number is".
7. **Report**: path, the decisions taken by default, the open questions. Nothing is committed (the user does git).

## Keeping a spec current

- `Status` is one line and always current; when something is built, fill §8 Built (files per repo, tests run with their result, what is left).
- Decisions get a date. Superseded text is replaced, not appended under it.
