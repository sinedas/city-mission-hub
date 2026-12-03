---
name: sync-remote
description: Fetch a repo's remote branch and check that the local files match it (content, missing or extra files, executable bit, unpushed commits); if they match, point the local branch at the remote without touching the files, then offer to update the state of the related specs (and /verify). Use after changes were pushed from another computer ("paimk iš remote", "patikrink ar atitinka", "sync with remote"), or /sync-remote [repo] [branch].
---

# Sync with the remote

The usual case: changes were carried here as a diff (`/pack-changes`), committed and pushed on the other computer. Locally the same changes sit uncommitted; this checks that they match the pushed commit and then makes git agree. Script: `sync_remote.py` in this folder. Fetching from GitHub is fine on a restricted machine; nothing here calls our services.

## Steps

1. **Which repo and branch.** From the request; branch defaults to the checked-out one.
2. **Compare** (changes nothing): `python3 <hub>/.claude/skills/sync-remote/sync_remote.py <repo> [--branch <b>]`. It fetches, then lists: content differs, only in remote, only local, permission bit differs, unpushed local commits, ignored files (left alone).
3. **Report** what it found, short. Then:
   - **Files match** (exit 0): run it again with `--align`. That points the local branch at the remote and leaves the files as they are. Say what `git status` shows afterwards; a remaining `M` with only a mode change means the executable bit differs (see below).
   - **Files differ** (exit 3): change nothing. Show the differences (`git -C <repo> diff origin/<b> -- <file>` for a file that exists on both sides) and ask the user which side is right. Taking the remote over local changes discards work: only after the user says so, and copy the local versions to the scratchpad first.
   - **Local commits not on the remote**: `--align` refuses; ask the user (push them, or rebase).
4. Never commit or push.
5. **Spec state** (after a successful `--align`, not for `city-mission-hub` itself). The push is the moment a spec's state moves on, so bring the specs up to date:
   - Pushed files: `git -C <repo> diff --name-only <old local HEAD from the "Local:" line>..origin/<b>`.
   - Related specs in `city-mission-hub/specs/`: those that name these files or this repo in their Changes / Built sections, and those whose `Status` says "uncommitted" for this repo. Read their `Status` and §Built.
   - What the push means here: backend `prod` → deployed to Cloud Run; data `stage` → live content; web / workspace `main` → deployed to Cloudflare Pages; app `prod` / `prod2` → a build is made, release to the stores unknown; other branches → committed only. Migrations in the push are not applied by it (say so if one is there).
   - Ask the user in one question, per spec: update `Status` to the new state (proposed line shown, e.g. "Committed `abc1234` 2026-12-03 on `prod`, deployed; device check pending")? Run `/verify` first if §Built has no test results or the spec lists checks not done? Is something done that the code cannot show (device check, store release)?
   - Then update only what the user agreed: the `Status` line (replace, don't append), §Built (commit, date, tests and result), the spec's mark (✅ 🟡 ⬜ ➖) in `specs/README.md`. Say which spec files changed.

## Executable bit

A commit made on Windows stores scripts as `100644` even if they are executable here. The fix is in git, on either machine: `git update-index --chmod=+x <file>`, then commit.
