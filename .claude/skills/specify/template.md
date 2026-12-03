# <Title>

**Created**: YYYY-MM-DD
**Status**: <one line, kept current: Draft · Approved · Built YYYY-MM-DD (uncommitted / committed, which repo and branch) · Device check pending · Done>
**Priority**: <Low / Medium / High, with the reason in a few words>
**Input**: "<the user's request, quoted or closely paraphrased>"

## 1. Goal

What should be different for the player / the owner, and why now. Two to five sentences.

## 2. What exists today (checked in code)

Facts with `repo/path/file.ts:line`. Say what was checked and what is a guess. Include the lifecycle that matters: cold start, active game, offline, old app builds still in use.

## 3. Changes

What to build, per repo. Enough for someone else to build it: files, data shapes, flags, migrations (ask before schema changes), new dependencies (ask first). Mark stages if there are several.

## 4. Tests

- Unit / integration tests to write (offline; see `docs/testing.md`).
- Device checks: steps and what counts as a pass.

## 5. Decisions

- YYYY-MM-DD: <decision> — <why>.

## 6. Considered and not pursued

- <option> — <why not>.

## 7. Open questions

- <question> (who answers it)

## 8. Built

Filled in when built: date, files changed per repo, tests run and their result, what is left (device check, deploy, migration to apply).
