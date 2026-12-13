# City Mission hub

Project docs, specs and the Claude Code config for City Mission (code name City Alert).

## Setup on a machine

All repos sit side by side in one folder (`citiy-alert-project/`). After cloning this one there:

```bash
cd city-mission-hub
./setup.sh        # links ../.claude here; machine restricted (default). ./setup.sh open on a machine that may call the services
npm install     # docs viewer
```

Start Claude Code in the parent folder (`citiy-alert-project/`).

## Reading the docs

```bash
npm run docs    # http://localhost:3000
```

Plain Markdown with Mermaid diagrams; GitHub shows the same files.

| Folder | What |
|--------|------|
| `.claude/` | `CLAUDE.md` (rules, repos, checks), `settings.json`, statusline, `skills/`: `specify` (new spec in `specs/` from a description, checked against the code), `verify` (check a change before commit: baseline checks, rules, conventions, spec), `pack-changes` (stage + diff + base64 to move changes to another computer), `sync-remote` (after the push there: check local files = remote, align, then offer to update the related specs' state and run `/verify`), `new-mission` (start a mission in `city-alert-data`, hidden until ready; see `docs/missions.md`), `bundle-missions` (copy missions into the app bundle before a build) |
| `docs/` | architecture, conventions, deployment, environments, running locally, testing, how sessions work |
| `machines/` | machine profiles: restricted (default) or open |
| `tools/` | `block-net.cjs` (blocks outside connections in test runs), `fetch-clean-doc.sh` (vendor docs behind an SPA as plain text, e.g. Montonio; see `fetch-clean-doc.md`) |
