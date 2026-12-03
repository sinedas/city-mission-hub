---
name: pack-changes
description: Stage a repo's changes and pack them as a diff plus one-line base64 (copied to the clipboard) to move them to another computer. Use when the user asks to pack, stage and encode, or carry changes over ("supakuok pakeitimus", "sustage'ink ir base64", "perkelti į kitą kompiuterį"), or types /pack-changes [repo] [all | paths].
---

# Pack changes

Moves uncommitted changes to another computer without a commit: `git diff --staged --binary`, base64 in one line, copied to the clipboard. Script: `pack.sh` in this folder. Nothing is committed or pushed.

## Steps

1. **Which repo.** From the request or the files changed in this conversation (`city-alert`, `city-alert-backend`, …, all under the workspace folder). Ask if it is not clear.
2. **What to stage.** Run `git -C <repo> status --short` first.
   - The user named files or said "all": use that.
   - Otherwise stage the files that belong to the change. Show the list; if there are untracked files that look unrelated (logs, `.csv`, `.diff`, build output, screenshots), list them and ask before including them.
   - Already staged and nothing else asked: pack as is.
3. **Pack.** `bash <hub>/.claude/skills/pack-changes/pack.sh <repo> --all`, or `… <repo> <path>…`, or `… <repo>` (staged only). The script stops if a staged file looks like a secret (`.env`, keys, credentials) or the diff holds a private key: report that, do not work around it.
4. **Report** in a few lines: repo and branch, files, the `.diff` and `.b64` paths (full paths, in the temp folder), size, SHA-256, whether it is on the clipboard. Say that the changes stay staged (not committed) and how to undo it: `git -C <repo> restore --staged .`.

## The other computer

Save the base64 as `base64.diff` in the repo root, then (Windows, as `city-alert-tools/gemini_git.bat`):

```bat
certutil -decode base64.diff changes.diff
git apply --check changes.diff && git apply changes.diff
```

`--check` first: it applies all or nothing; `--reject` leaves `.rej` files and half-applied changes. The SHA-256 of `changes.diff` (`certutil -hashfile changes.diff SHA256`) must match the one reported here.
