# city-alert-ai audit (2026-12-03)

**Status**: Done 2026-12-03 — rebuilt as `city-mission-hub` (rules, docs, specs, skills); `city-alert-ai` is an archive. Not done by choice: agents, `npm run check`, runbooks, release checklist (when needed). (status updated 2026-12-03)

**Scope**: the city-alert-ai repo as the working tool: what loads into every Claude Code session, commands, skills, agents, specs, memory.
**Lens**: one developer, results first. A rule or file is worth keeping only if it changes what gets built, or protects against a real loss.
**Method**: read the repo; counted slash commands in the 33 City Alert sessions (2026-11-03 … 2026-12-03, `~/.claude/projects`). Findings only, nothing changed.

## 1. Summary

The specs work: since 004 every feature has one living document (status at the top, decisions, what is built, what is open) and that is what the sessions actually use. Most of the rest is the generic AI-Kit around it, written for team analysis projects: it loads into every session, is not used, and in places contradicts how the work is done. The important project rules live in machine-local memory, and the repo itself has no remote.

| | Fact |
|---|---|
| Commits / remote | 1 commit, no remote, 87 changed files not committed |
| Loaded into every session | ~57 KB (~14k tokens) via `CLAUDE.md` imports; 23 KB of it is the legacy-analysis constitution |
| `/n-*` commands used in City Alert sessions (last month) | 0 (all `/n-*` use is from other projects) |
| Agents used | `general-purpose` 12, `fork` 4, `web-fetch` 2; the kit's architecture / documentation / verification agents 0 |
| Spec format | full flow (spec → plan → tasks → checklists) only in 001–003; 004–018 one document each |
| Memory | 43 auto-memory files, outside the repo, only on this machine |

## 2. Findings, ranked

| # | Finding | Why it matters | Fix | Cx |
|---|---------|----------------|-----|----|
| 1 | **No remote, one commit, 87 uncommitted files** (platform audit item 1). Root holds `posthog.csv` (1 MB PostHog export) and `changes.diff` (0.5 MB); `specs/009…/*.log` are prod logs (one email) | All specs and decisions exist on one disk | Delete or gitignore the CSV, diff and logs (keep excerpts in the spec), commit, push to a private remote | LOW |
| 2 | **The rules that matter live only in auto memory**: no commits, never call backend / GCP, tests offline only, never run workspace, no `.env` reading. The repo's `CLAUDE.md` says other things ("Run lint before committing", "Push directly to main") | A new machine or a cleared memory loses exactly the rules that prevent damage | Put them in `.claude/CLAUDE.md` → Boundaries; memory then keeps only preferences and pointers | LOW |
| 3 | **Legacy-analysis constitution loaded in every session** (23 KB): "NEVER modify source code", "NEVER write implementation code", mandatory gates with AskUserQuestion. Same for `hooks.json`: legacy hooks, and not a file Claude Code reads (hooks live in `settings.json`); if active, it would block `.sql` edits, i.e. migrations | ~6k tokens per session of instructions that are the opposite of the work; the model has to ignore part of its constitution | Drop the `@legacy-analysis-constitution.md` import (load it only in `/n-60x` commands); delete or move `hooks.json` | LOW |
| 4 | **Test rule nobody can follow**: `coding-standards.md` requires unit + integration + E2E for everything, "no exceptions" unless you type a fixed sentence. There is no device E2E; the rule is ignored every time | A rule that is always broken teaches that the rules are optional | Replace with the real definition of done: unit tests for logic, offline integration tests where possible, no new tsc / eslint errors against the baseline, a device check list in the spec | LOW |
| 5 | **Constitutions drift from the code**: migrations "up to 16" (there are 31), Leaflet-only maps, Cloud Tasks deps not in `package.json`, `security-rules.md` / `tech-stack.md` referenced but missing, store sizes | Wrong facts in always-loaded context get repeated as truth | Keep only facts not visible in the code (decisions, boundaries, env names); delete inventories (file trees, versions) the model can read itself | MEDIUM |
| 6 | **Knowledge in three places**: spec status lines, 43 memory files, `specs/overal_backlog.md` (stale: Biržai, Kaunas fixed circle done). Memory index still says "START HERE: open threads 2026-11-06" | Hard to know what is current; old items get picked up again | One backlog (the specs' open lists + one index), memory as pointers only. A short weekly pass: close done items, refresh "START HERE" | LOW |
| 7 | **Unused tooling adds noise**: 25 `/n-*` commands, 6 agents, 10 kit skills (docx, internal-comms, c4, arc42, …), and each kit skill appears twice in the skill list (`city-alert-ai:*` copies) | Every description is in every session's context and competes when the model picks a tool | Keep what you use (specify, maybe verify); move the legacy (600–620), E2E-web (300–304), knowledge-graph (900) commands and the unused skills to an `archive/` folder outside `.claude` | LOW |
| 8 | **Spec folder hygiene**: two `015-…`, `specs/main` (kit sample), empty `specs/§`, images in the `specs` root | Small, but it is the index of your work | Renumber the pentagram spec 020, remove `main` and `§`, move images into their spec | LOW |

## 3. What is missing (would pay off)

| # | Item | Where it would have helped |
|---|------|---------------------------|
| A | **Release checklist** (one file, used before every store build): version / build number, OTA channel, `covers:sync` + `markers:missions-map`, app `config/missions.json` = data repo `missions.json` (colours, covers), data branch diff, iOS + Android device check, PostHog flags | 2026-12-02: app list red, data repo pink → release build would show flags without covers |
| B | **`npm run check` per repo** comparing tsc / eslint against a stored baseline (app: 106 tsc errors) plus tests; "done" means it passes | Every change today is checked by hand-picked commands |
| C | **Spec-lite template** for the format you already use: Status · Decisions · Built · Not done · Device check · Open questions | New specs start from the old speckit template or from memory |
| D | **Two commands for your real loops**: `/log` (paste a Metro / device log → what it says about timing, memory, errors, compared with the last one) and `/release-check` (runs A) | Log reading is the most frequent task in these sessions |
| E | **Permission allowlist** for the read-only commands you approve every time (`/fewer-permission-prompts`) | Fewer interruptions |

## 4. Suggested order

1. 1 + 2 (protect the work, move the real rules into the repo).
2. 3 + 4 + 7 (smaller, truer context; mostly deleting).
3. A (release checklist) before the next store build.
4. 5, 6, 8, then B–E when convenient.

Superseded by §5 (2026-12-03): rebuild as a new repo instead of cleaning this one in place.

## 5. Plan: new repo `city-alert-ai2` (decided 2026-12-03, not started)

**Why new instead of cleaning**: one commit, no remote, nothing to lose in history; most of the repo is the generic AI-Kit, so cleaning means deleting more than keeping. The old repo stays untouched as an archive (the kit may serve other projects).

**Carried over**

| Take | Leave |
|------|-------|
| `specs/` (cleaned: logs out, pentagram spec renumbered, `main` and `§` removed, images into their spec) | Legacy analysis: constitution, process, `hooks.json`, `/n-60x` |
| Facts not visible in the code: architecture, decisions, external services, environments (cut down from `architecture.md` and the constitutions) | Inventories that go stale: file trees, versions, migration counts |
| The rules now only in auto memory: no commits / pushes, no calls to our backend or GCP, offline tests only, never run workspace, no `.env` reading, ask before dependencies and schema changes | `/n-*` commands, kit agents and skills |
| `setup.sh` | `posthog.csv`, `changes.diff`, prod logs |

**Layout**

```
city-alert-ai2/
├── .claude/
│   ├── CLAUDE.md          short (~3–5 KB): repos, rules, how to check, where specs live
│   ├── settings.json      permission allowlist, statusline
│   ├── agents/            reviewer (Sonnet), checker (Haiku)
│   └── commands/          /log, /release-check
├── context/               architecture, decisions, environments: read on demand, not imported
├── checklists/release.md
├── templates/spec.md      Status · Decisions · Built · Not done · Device check · Open questions
├── specs/
└── setup.sh
```

Every session loads only `CLAUDE.md` (~1–2k tokens instead of ~14k); the rest is read when a task needs it.

**One symlink**: Claude Code reads `.claude/` from the folder it starts in (`citiy-alert-project`, not a git repo), so `citiy-alert-project/.claude -> city-alert-ai2/.claude` keeps the config versioned. `.ai` and `.ai_project_memory` links go: `CLAUDE.md` refers to `city-alert-ai2/context/…` by path. Rejected: making the workspace root itself the config repo (every tool would see the workspace as one repo; a wrong `git add` at the root could pick up the other repos).

**Parallel work and cheaper models**

| Work | Who |
|------|-----|
| Tests, tsc, lint | no model: `npm run check` per repo against a stored baseline, run in the background |
| Review of a finished change (diff only, not the author's conclusions) | `reviewer` agent, Sonnet |
| Log reading; data and translation parity (LT/EN/PL/RU, app `missions.json` = data repo, colours, covers) | `checker` agent, Haiku |
| A well-specified task in another repo, files not shared | Sonnet in a separate worktree, later, only if the above pays off (merging is the user's git work) |
| Decisions, design, deep debugging | main session |

Agent findings are candidates, verified before they count (audit 018 item 4 came from an audit agent and was overstated). Agents need the rules in the repo's `CLAUDE.md`, they do not get the auto memory.

**Steps**

1. Create `city-alert-ai2` beside the old repo and fill it; old repo untouched.
2. User reviews; `setup.sh` points `.claude` at the new repo (switching back is one command).
3. User makes the first commit and pushes to a private remote.
4. Auto memory trimmed to preferences and pointers.
5. `npm run check` in app and backend; the two agents; try for two weeks, then compare what they found that was real with what they cost.

**Open question**: City Alert only, or also `city-mission-verslas` (business documents)? Decides whether rules and context are written for one project or two.

### 5.1 Project documentation hub (added 2026-12-03)

The new repo also holds the project documentation, now spread over `city-alert/docs`, backend README / docs, `.ai_project_memory` and the specs. One source for the user and the AI: what the user reads is the context the AI needs; `CLAUDE.md` points to it. Name: **`city-mission-hub`** (repo created by the user 2026-12-03), symlink `.claude -> city-mission-hub/.claude`. Iteration 1 built 2026-12-03 (rules, settings with deny rules, architecture / testing / sessions docs, `tools/block-net.cjs`, Docsify); symlink not switched yet.

| Where | What |
|-------|------|
| hub `docs/` | cross-repo: `architecture.md` (components, data flow, Mermaid), `environments.md` (variables: name, purpose, where set — EAS profile, Cloud Run, Secret Manager, GitHub secrets, `url.json`; **never values**), `deployment.md` (app EAS / OTA, backend Cloud Run, web / workspace Cloudflare, data), `design.md` (design rules, Storybook), `decisions/` (short decision records), `runbooks/` (rollback, content revert, cost-limit incident) |
| each repo's README / `docs/` | that repo only: how to run, API reference, scripts; the hub links, does not copy |
| hub `specs/` | features and their state, as now. **Moved 2026-12-03**: index `specs/README.md`; 009 run logs dropped (summaries stay in `spec.md`); `specs/main` (outdated March redesign, superseded by `005-native-maps/task-screens-redesign.md`), `§`, `herbai.webp`, `Image.webp` not carried over; pentagram spec renumbered 020; `overal_backlog.md` → `backlog.md`; `posthog.csv`, `changes.diff` stay in the old repo. New specs only here |

Not Notion / Confluence: the AI would not see it in git and the two would drift apart.

**Viewing on localhost: Docsify** (chosen 2026-12-03, lightweight). No build: `index.html` (~20 lines: Docsify, search, Mermaid plugins) renders the `.md` files in the browser; `_sidebar.md` is the menu. `package.json` with `docsify-cli` as a pinned dev dependency, `npm run docs` → http://localhost:3000. Serves the whole repo, so the specs show too; edits show on refresh. Later, if wanted: the same files on Cloudflare Pages behind Cloudflare Access (private only). Alternatives looked at: VitePress (nicer, more setup), MkDocs Material (Python).

Also from the web: private GitHub renders Markdown and Mermaid; Claude Code on the web (claude.ai/code) can read and edit specs / docs (a cloud session sees only the repos given to it, not the local workspace).

### 5.2 Commands to carry over (added 2026-12-03)

Commands cost little (only a one-line description per session), but most are unused and all depend on the old paths (`.ai/2_templates`, constitutions), so they are adapted, not copied. Use across all projects in the last sessions: `n-104` 10, `n-401` 7, `n-107` 6, `n-106` 4, `n-201` 4, `n-202` 2; in City Alert 0 in the last month.

| Command | Decision |
|---------|----------|
| `n-104-specify` | keep, writes the new spec template |
| `n-401-verify` | keep, checks against the new `CLAUDE.md` rules; may start the `reviewer` agent |
| `n-106-plan`, `n-107-tasks`, `n-201-implement` | optional, for a larger feature; new paths |
| `n-105-clarify`, `n-202-test` | optional |
| legacy 600–620, E2E web 300–304, 900, 001, 000, 403, 108, 402 | not carried over; stay in the old repo |
