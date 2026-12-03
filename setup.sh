#!/bin/bash
# Sets up this machine for the hub:
#  1. links <parent>/.claude to this repo's .claude (Claude Code is started in the parent folder);
#  2. machine profile: restricted (default) or open.
#     open       -> ~/.claude/city-mission.local.md imports machines/open.md (lifts the default rules)
#     restricted -> that file is removed, so CLAUDE.md's restricted rules apply
#     If this machine has no .claude/settings.local.json yet, the profile's deny rules are copied there.
# Usage: ./setup.sh [open|restricted]
set -e
HUB_DIR="$(cd "$(dirname "$0")" && pwd)"
PARENT_DIR="$(dirname "$HUB_DIR")"
HUB_NAME="$(basename "$HUB_DIR")"
TARGET="$PARENT_DIR/.claude"
PROFILE="${1:-restricted}"
MACHINE_FILE="$HOME/.claude/city-mission.local.md"

case "$PROFILE" in
  open|restricted) ;;
  *) echo "Profile must be open or restricted" >&2; exit 1 ;;
esac

if [ -e "$TARGET" ] && [ ! -L "$TARGET" ]; then
  echo "$TARGET exists and is not a symlink; move it away first." >&2
  exit 1
fi
[ -L "$TARGET" ] && echo "Was: .claude -> $(readlink "$TARGET")"
ln -sfn "$HUB_NAME/.claude" "$TARGET"
echo "Now: .claude -> $HUB_NAME/.claude"
echo "Back to the old config (run in $PARENT_DIR): ln -sfn city-alert-ai/.claude .claude && ln -sfn city-alert-ai/.ai .ai && ln -sfn city-alert-ai/.ai_project_memory .ai_project_memory"

if [ "$PROFILE" = open ]; then
  mkdir -p "$HOME/.claude"
  printf '# This machine: profile "open" (written by city-mission-hub/setup.sh)\n\n@%s\n' "$HUB_DIR/machines/open.md" > "$MACHINE_FILE"
  echo "Machine: open (~/.claude/city-mission.local.md -> machines/open.md)"
else
  rm -f "$MACHINE_FILE"
  echo "Machine: restricted (default rules in CLAUDE.md)"
fi

LOCAL="$HUB_DIR/.claude/settings.local.json"
if [ -f "$LOCAL" ]; then
  echo "Kept existing .claude/settings.local.json; compare its deny rules with machines/$PROFILE.settings.json"
else
  cp "$HUB_DIR/machines/$PROFILE.settings.json" "$LOCAL"
  echo "Deny rules: .claude/settings.local.json from machines/$PROFILE.settings.json"
fi
