#!/usr/bin/env bash
# Official Antigravity lifecycle hook adapter for MTMR Intelligent Touch Bar.
# Always outputs valid JSON `{}` and exits 0 so it never disrupts Antigravity.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EMITTER="$SCRIPT_DIR/agent-event.sh"

# Read stdin payload without blocking if empty
PAYLOAD=$(cat 2>/dev/null || true)

# Parse only the top-level fields we need using pure lightweight pattern extraction
# (fast path avoids heavy interpreter startup on every hook call).
extract_str() {
  printf '%s' "$PAYLOAD" | sed -n 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1
}

EVENT=$(extract_str "hookEventName")
REASON=$(extract_str "terminationReason")
ERR=$(extract_str "error")

STATE=""
case "$EVENT" in
  SessionStart)
    STATE="IDLE"
    ;;
  PreInvocation)
    STATE="THINKING"
    ;;
  PostToolUse)
    if [ -n "$ERR" ]; then
      STATE="ERROR"
    else
      STATE="EXECUTING"
    fi
    ;;
  PostInvocation)
    STATE="THINKING"
    ;;
  Stop)
    case "$REASON" in
      ERROR)
        STATE="ERROR"
        ;;
      USER_CANCELED)
        STATE="IDLE"
        ;;
      *)
        STATE="COMPLETED"
        ;;
    esac
    ;;
esac

if [ -n "$STATE" ] && [ -x "$EMITTER" ]; then
  "$EMITTER" "antigravity" "$STATE" "com.google.antigravity" "ANTIGRAVITY" "$EVENT" >/dev/null 2>&1 || true
fi

printf '{}\n'
exit 0
