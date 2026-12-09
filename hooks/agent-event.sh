#!/usr/bin/env bash
# Generic atomic AI agent state emitter for mtmr-hub (<5ms, zero dependencies).
# Usage: agent-event.sh <agent_id> <state> [bundle_id] [display_name] [detail]
set -euo pipefail

AGENT_ID="${1:-}"
STATE="${2:-IDLE}"
BUNDLE_ID="${3:-}"
DISPLAY_NAME="${4:-}"
DETAIL="${5:-}"

if [ -z "$AGENT_ID" ]; then
  exit 0
fi

BASE_DIR="${MTMR_TOUCHBAR_DIR:-$HOME/.config/mtmr-touchbar}"
AGENTS_DIR="$BASE_DIR/cache/agents"
mkdir -p "$AGENTS_DIR"

# Sanitize agent id for filename
SAFE_ID=$(printf '%s' "$AGENT_ID" | tr -cd 'A-Za-z0-9._-')
[ -n "$SAFE_ID" ] || exit 0

escape_json() {
  printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr '\n\r\t' '   '
}

NOW=$(date +%s)
E_AGENT=$(escape_json "$SAFE_ID")
E_STATE=$(escape_json "$STATE")
E_BUNDLE=$(escape_json "$BUNDLE_ID")
E_NAME=$(escape_json "$DISPLAY_NAME")
E_DETAIL=$(escape_json "$DETAIL")

TARGET="$AGENTS_DIR/$SAFE_ID.json"
TMP="$AGENTS_DIR/.$SAFE_ID.tmp.$$"

printf '{"agent":"%s","state":"%s","bundleId":"%s","displayName":"%s","detail":"%s","updatedAt":%s}\n' \
  "$E_AGENT" "$E_STATE" "$E_BUNDLE" "$E_NAME" "$E_DETAIL" "$NOW" > "$TMP"
mv -f "$TMP" "$TARGET"
