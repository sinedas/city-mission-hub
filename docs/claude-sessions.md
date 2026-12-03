# How Claude Code sessions work here

## Where a session starts

Start `claude` in `citiy-alert-project/`. That folder is the session's project: Claude Code reads its config from `citiy-alert-project/.claude/`, which is a symlink to `city-mission-hub/.claude/`.

Starting it in a sub-folder (e.g. `city-alert/`) is a different project: none of this config, a separate auto memory.

## What is loaded at the start of every session

| What | From | Shared? |
|------|------|---------|
| Project instructions | `.claude/CLAUDE.md` (this repo), plus files it pulls in with `@path` | yes, in git |
| Machine rules | restricted by default (in `CLAUDE.md`); `~/.claude/city-mission.local.md` marks a machine open (`./setup.sh open`) | default in git, override on the machine |
| User instructions | `~/.claude/CLAUDE.md` (none now) | no, this machine |
| Auto memory index | `~/.claude/projects/<workspace path>/memory/MEMORY.md`; each line points to one memory file, read when relevant | no, this machine |
| Names and one-line descriptions of commands, skills, agents | `.claude/commands/`, `.claude/skills/`, `.claude/agents/`, plugins | yes / no |

All of it is in the context of every message, so it costs tokens every time. That is why `CLAUDE.md` is short and the rest of the docs are read only when a task needs them. A `CLAUDE.md` inside a sub-folder (e.g. `city-mission-verslas/CLAUDE.md`) is added when Claude works with files there.

## Settings and permissions

| File | Scope |
|------|-------|
| `~/.claude/settings.json` | you, every project: model, effort, theme |
| `.claude/settings.json` | this project, in git: statusline, `allow` (commands that run without asking), `deny` |
| `.claude/settings.local.json` | this project, this machine only (gitignored): approvals collected with "don't ask again" |

A `deny` rule wins over any `allow`. Shared `settings.json` denies `git commit` and `git push`; `setup.sh` adds the machine profile's in `settings.local.json` (restricted: `gcloud`, any command with `run.app`, reading `.env` files). They are local because a shared deny could not be lifted on an open machine.

## Memory

- **Auto memory** (`~/.claude/projects/<folder>/memory/`): facts Claude saves between sessions (your preferences, project state). Only on this machine and only for sessions started in that folder. Not a place for rules: they are in `CLAUDE.md` (restricted by default) and, for an open machine, `~/.claude/city-mission.local.md`.
- **The conversation itself**: when a session gets long, older parts are summarized to make room. Details can get lost in the summary, so decisions belong in the spec, not only in the chat.

## Sessions and history

- Every session is saved as `~/.claude/projects/<folder>/<session-id>.jsonl`.
- `claude --continue` reopens the last session, `claude --resume` (or `/resume`) lets you pick one.
- `/clear` starts with an empty context; `/context` shows what takes space; `/model` and `/effort` switch model and thinking depth.

## Subagents

A subagent is a separate Claude with its own context: it gets the task text and the project instructions, not this conversation and not the auto memory. It returns only a summary. Useful for parallel or independent work (review, log reading, searching many files); its findings are checked before they count. Agents with a fixed model live in `.claude/agents/<name>.md` (`model: sonnet` / `haiku` in the front matter).

## From the web (claude.ai/code)

A cloud session works on a GitHub repo cloned on a remote machine. With `city-mission-hub` it gets this `CLAUDE.md`, the docs and the specs. It does not see the other local repos, the auto memory, or anything on this computer; good for reading and editing docs and specs.
