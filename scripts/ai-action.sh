#!/usr/bin/env bash
# Touch Bar tap actions for the AI Agent Status widget.
#   ai-action.sh focus  -> activates the currently shown AI agent's macOS app
#   ai-action.sh cycle  -> cycles to the next active AI agent when multiple are running
set -euo pipefail

MODE="${1:-focus}"
BASE_DIR="${MTMR_TOUCHBAR_DIR:-$HOME/.config/mtmr-touchbar}"
CACHE_DIR="$BASE_DIR/cache"
CURRENT_JSON="$CACHE_DIR/ai-current.json"
CYCLE_FILE="$CACHE_DIR/agents/.cycle"

case "$MODE" in
  focus)
    if [ -f "$CURRENT_JSON" ]; then
      BUNDLE_ID=$(sed -n 's/.*"bundleId"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$CURRENT_JSON" | head -n 1)
      if [ -n "$BUNDLE_ID" ]; then
        /usr/bin/open -b "$BUNDLE_ID" >/dev/null 2>&1 || true
      fi
    fi
    ;;
  cycle)
    mkdir -p "$CACHE_DIR/agents"
    printf '%s.%s\n' "$(date +%s)" "$$" > "$CYCLE_FILE"
    ;;
esac
