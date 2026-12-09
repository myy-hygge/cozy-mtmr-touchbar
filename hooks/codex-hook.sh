#!/usr/bin/env bash
# Ready-to-enable adapter for OpenAI Codex CLI (`notify` in ~/.codex/config.toml).
# Enable "codex" in ~/.config/mtmr-touchbar/config.json after installing Codex.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EMITTER="$SCRIPT_DIR/agent-event.sh"
RAW="${1:-}"

if [ -z "$RAW" ] && [ ! -t 0 ]; then
  RAW=$(cat 2>/dev/null || true)
fi

EVENT_TYPE=$(printf '%s' "$RAW" | sed -n 's/.*"type"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)

STATE="IDLE"
case "$EVENT_TYPE" in
  agent-turn-complete|turn.completed)
    STATE="COMPLETED"
    ;;
  approval-requested|permission.requested)
    STATE="NEEDS APPROVAL"
    ;;
  tool-call|exec.started)
    STATE="EXECUTING"
    ;;
  turn.started|thinking)
    STATE="THINKING"
    ;;
  error|turn.failed)
    STATE="ERROR"
    ;;
esac

if [ -x "$EMITTER" ]; then
  "$EMITTER" "codex" "$STATE" "com.openai.codex" "CODEX" "$EVENT_TYPE" >/dev/null 2>&1 || true
fi
