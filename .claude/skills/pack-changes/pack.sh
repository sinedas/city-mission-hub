#!/bin/bash
# Packs a repo's changes for moving to another computer: stages them, writes
# `git diff --staged --binary` and its base64 (one line, copied to the clipboard).
# The other side: base64-decode to a .diff and `git apply` it (e.g. certutil -decode
# on Windows, as city-alert-tools/gemini_git.bat does).
#
# Usage:
#   pack.sh <repo> --all          stage everything (git add -A), then pack
#   pack.sh <repo> <path>...      stage these paths, then pack
#   pack.sh <repo>                pack what is already staged
#
# Stops without packing when a staged file looks like a secret (.env, keys,
# credentials) or the diff contains a private key. Nothing is committed.
set -euo pipefail

REPO="${1:?usage: pack.sh <repo> [--all | <path>...]}"
shift
cd "$REPO"
git rev-parse --is-inside-work-tree >/dev/null
NAME="$(basename "$(git rev-parse --show-toplevel)")"

if [ "${1:-}" = "--all" ]; then
  git add -A
elif [ $# -gt 0 ]; then
  git add -- "$@"
fi

STAGED="$(git diff --staged --name-only)"
if [ -z "$STAGED" ]; then
  echo "Nothing staged in $NAME." >&2
  exit 1
fi

SECRET_NAMES='(^|/)(\.env(\..*)?|.*\.pem|.*\.key|.*\.p12|.*\.keystore|.*\.jks|credentials[^/]*|service-account[^/]*\.json|.*-sa-key[^/]*\.json)$'
SUSPECT="$(printf '%s\n' "$STAGED" | grep -E "$SECRET_NAMES" | grep -vE '\.env\.example$' || true)"
if [ -n "$SUSPECT" ]; then
  echo "Stopped: staged files look like secrets:" >&2
  printf '  %s\n' $SUSPECT >&2
  echo "Unstage them (git restore --staged <file>) and run again." >&2
  exit 2
fi

OUT_DIR="${TMPDIR:-/tmp}/city-mission-pack"
mkdir -p "$OUT_DIR"
STAMP="$(date +%Y%m%d-%H%M%S)"
DIFF="$OUT_DIR/$NAME-$STAMP.diff"
B64="$OUT_DIR/$NAME-$STAMP.b64"

git diff --staged --binary > "$DIFF"
if grep -qE -- '-----BEGIN [A-Z ]*PRIVATE KEY-----' "$DIFF"; then
  echo "Stopped: the diff contains a private key. Nothing packed." >&2
  rm -f "$DIFF"
  exit 2
fi

base64 -i "$DIFF" | tr -d '\n' > "$B64"
COPIED="no"
if command -v pbcopy >/dev/null; then
  pbcopy < "$B64"
  COPIED="yes"
fi

FILES="$(printf '%s\n' "$STAGED" | wc -l | tr -d ' ')"
echo "Repo:      $NAME ($(git symbolic-ref --short -q HEAD || echo detached))"
echo "Files:     $FILES staged"
printf '%s\n' "$STAGED" | sed 's/^/           /'
echo "Diff:      $DIFF ($(wc -c < "$DIFF" | tr -d ' ') bytes)"
echo "Base64:    $B64 ($(wc -c < "$B64" | tr -d ' ') chars)"
echo "SHA-256:   $(shasum -a 256 "$DIFF" | cut -d' ' -f1)  (of the .diff)"
echo "Clipboard: $COPIED"
