# Machine profiles

**Restricted is the default.** `CLAUDE.md` holds the restricted rules (no calls to our backend or GCP, tests offline only, workspace never run, no `.env`), so a machine with nothing set up, or a cloud session, works restricted.

A machine that may do more is marked open, outside git:

```bash
./setup.sh open          # writes ~/.claude/city-mission.local.md -> machines/open.md
./setup.sh               # restricted (default): removes that file if present
```

`setup.sh` also creates `.claude/settings.local.json` for the machine if it has none: the deny rules of the profile (`restricted.settings.json`: `gcloud`, any command with `run.app`, reading `.env`; `open.settings.json`: none). An existing one is kept; merge by hand. These deny rules are local on purpose: a deny in the shared `settings.json` could not be lifted on an open machine.

| Profile | Instructions | Deny rules |
|---------|--------------|------------|
| restricted (default) | `CLAUDE.md` → "Machine rules" | [restricted.settings.json](restricted.settings.json) |
| open | [open.md](open.md): lifts the default | [open.settings.json](open.settings.json) |
