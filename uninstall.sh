#!/usr/bin/env bash
# Safe, reversible uninstaller and rollback script for Cozy MTMR Touch Bar.
# - Unloads and removes the com.cozytouchbar.mtmr-hub LaunchAgent.
# - Cleanly removes only Cozy MTMR Touch Bar AI hooks (preserving unrelated user hooks).
# - Restores MTMR's items.json in-place from items.default.backup.json.
# - Optionally restores stock MTMR.app from backup and re-enables Sparkle update checks.
# - Optionally removes ~/.config/mtmr-touchbar when --purge is passed.
set -euo pipefail

LAUNCHAGENT_LABEL="com.cozytouchbar.mtmr-hub"
INSTALL_DIR="$HOME/.config/mtmr-touchbar"
MTMR_APP="/Applications/MTMR.app"
MTMR_CONFIG_DIR="$HOME/Library/Application Support/MTMR"
LAUNCH_AGENTS_DIR="$HOME/Library/LaunchAgents"

ASSUME_YES=0
DRY_RUN=0
PURGE=0
NO_LAUNCH=0

usage() {
  cat <<'EOF'
Usage: ./uninstall.sh [options]

Options:
  -y, --yes                   Skip interactive confirmation prompts
      --dry-run               Show all planned rollback actions without modifying anything
      --purge                 Also delete the install directory (~/.config/mtmr-touchbar) after rollback
      --install-dir <DIR>     Installation directory (default: ~/.config/mtmr-touchbar)
      --mtmr-app <PATH>       Target MTMR.app path (default: /Applications/MTMR.app)
      --mtmr-config-dir <D>   MTMR Application Support directory (default: ~/Library/Application Support/MTMR)
      --launch-agents-dir <D> LaunchAgents directory (default: ~/Library/LaunchAgents)
      --no-launch             Do not call launchctl, modify MTMR defaults, or restart MTMR (for staged testing)
  -h, --help                  Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    -y|--yes) ASSUME_YES=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    --purge) PURGE=1; shift ;;
    --install-dir) INSTALL_DIR="$2"; shift 2 ;;
    --mtmr-app) MTMR_APP="$2"; shift 2 ;;
    --mtmr-config-dir) MTMR_CONFIG_DIR="$2"; shift 2 ;;
    --launch-agents-dir) LAUNCH_AGENTS_DIR="$2"; shift 2 ;;
    --no-launch) NO_LAUNCH=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "ERROR: Unknown option: $1" >&2
      usage >&2
      exit 1 ;;
  esac
done

confirm() {
  local prompt="$1"
  if [ "$ASSUME_YES" -eq 1 ]; then
    return 0
  fi
  if [ ! -t 0 ]; then
    echo "ERROR: Confirmation required ('$prompt'), but stdin is not interactive. Re-run with --yes." >&2
    exit 1
  fi
  local reply=""
  read -r -p "$prompt [y/N] " reply
  case "$reply" in
    [yY]|[yY][eE][sS]) return 0 ;;
    *) return 1 ;;
  esac
}

PLIST="$LAUNCH_AGENTS_DIR/${LAUNCHAGENT_LABEL}.plist"
MTMR_ITEMS="$MTMR_CONFIG_DIR/items.json"
MTMR_BACKUP="$MTMR_CONFIG_DIR/items.default.backup.json"
STOCK_APP="$INSTALL_DIR/backups/MTMR.v0.29.stock.app"
OPENCODE_PLUGIN="$HOME/.config/opencode/plugins/mtmr-status.js"
AGY_HOOKS="$HOME/.gemini/config/hooks.json"

echo "=== Cozy MTMR Touch Bar Uninstaller & Rollback ==="

if [ "$DRY_RUN" -eq 1 ]; then
  echo "[dry-run] Would perform the following rollback actions:"
  [ -f "$PLIST" ] && echo "  1. Unload and remove LaunchAgent: $PLIST" || echo "  1. LaunchAgent not present: $PLIST"
  [ -L "$OPENCODE_PLUGIN" ] && echo "  2. Remove OpenCode plugin symlink (if pointing to $INSTALL_DIR): $OPENCODE_PLUGIN" || echo "  2. No managed OpenCode symlink at: $OPENCODE_PLUGIN"
  [ -f "$AGY_HOOKS" ] && echo "  3. Remove only 'mtmr-touchbar-status' key from $AGY_HOOKS (preserving other hooks)" || echo "  3. No Antigravity hooks file at: $AGY_HOOKS"
  [ -f "$MTMR_BACKUP" ] && echo "  4. Restore $MTMR_ITEMS in-place from $MTMR_BACKUP" || echo "  4. No items backup found at: $MTMR_BACKUP"
  [ -d "$STOCK_APP/Contents" ] && echo "  5. Request confirmation, restore stock $MTMR_APP from $STOCK_APP, re-enable Sparkle checks, and relaunch MTMR" || echo "  5. No stock MTMR backup found at: $STOCK_APP"
  [ "$PURGE" -eq 1 ] && echo "  6. Remove install directory: $INSTALL_DIR"
  echo "[dry-run] Complete. No changes were made."
  exit 0
fi

# 1. Unload and remove LaunchAgent
if [ -f "$PLIST" ]; then
  if [ "$NO_LAUNCH" -eq 0 ]; then
    launchctl bootout "gui/$(id -u)" "$PLIST" 2>/dev/null || true
  fi
  rm -f "$PLIST"
  echo "  Removed LaunchAgent: $PLIST"
else
  echo "  LaunchAgent not found (skipping): $PLIST"
fi

# 2. Remove managed OpenCode plugin symlink only if it points into INSTALL_DIR
if [ -L "$OPENCODE_PLUGIN" ]; then
  TARGET_PATH="$(readlink "$OPENCODE_PLUGIN" || true)"
  case "$TARGET_PATH" in
    "$INSTALL_DIR/"*)
      rm -f "$OPENCODE_PLUGIN"
      echo "  Removed OpenCode plugin symlink: $OPENCODE_PLUGIN"
      ;;
    *)
      echo "  Preserved unrelated symlink at $OPENCODE_PLUGIN (-> $TARGET_PATH)"
      ;;
  esac
fi

# 3. Cleanly strip only mtmr-touchbar-status from Antigravity hooks.json
if [ -f "$AGY_HOOKS" ]; then
  python3 - "$AGY_HOOKS" <<'PY'
import json, os, sys
from pathlib import Path

p = Path(sys.argv[1])
try:
    raw = p.read_text(encoding="utf-8").strip()
    if not raw:
        sys.exit(0)
    data = json.loads(raw)
    if "mtmr-touchbar-status" in data:
        del data["mtmr-touchbar-status"]
        if data:
            p.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
            print(f"  Removed mtmr-touchbar-status hook from {p} (preserved other hooks)")
        else:
            os.remove(p)
            print(f"  Removed empty {p}")
except Exception as e:
    print(f"  WARN: Could not clean {p}: {e}", file=sys.stderr)
PY
fi

# 4. Restore original MTMR items.json in-place (preserving inode for MTMR hot-reload)
if [ -f "$MTMR_BACKUP" ]; then
  mkdir -p "$(dirname "$MTMR_ITEMS")"
  cat "$MTMR_BACKUP" > "$MTMR_ITEMS"
  echo "  Restored MTMR config in-place from: $MTMR_BACKUP"
else
  echo "  WARN: No items.json backup found at $MTMR_BACKUP (skipping items.json restore)" >&2
fi

# 5. Restore stock MTMR.app if backup exists
if [ -d "$STOCK_APP/Contents" ]; then
  if confirm "Restore original stock MTMR.app to $MTMR_APP from $STOCK_APP?"; then
    if [ "$NO_LAUNCH" -eq 0 ]; then
      osascript -e 'tell application "MTMR" to quit' 2>/dev/null || true
      sleep 1
      pkill -x MTMR 2>/dev/null || true
    fi
    rm -rf "$MTMR_APP"
    ditto "$STOCK_APP" "$MTMR_APP"
    echo "  Restored stock MTMR.app -> $MTMR_APP"
    if [ "$NO_LAUNCH" -eq 0 ]; then
      defaults write Toxblh.MTMR SUEnableAutomaticChecks -bool true 2>/dev/null || true
      open -a "$MTMR_APP"
      echo "  Re-enabled Sparkle automatic updates and relaunched stock MTMR."
    fi
  else
    echo "  Skipped restoring stock MTMR.app."
  fi
fi

# 6. Optional full purge of install directory
if [ "$PURGE" -eq 1 ] && [ -d "$INSTALL_DIR" ]; then
  if confirm "Permanently delete $INSTALL_DIR (including config.json and backups)?"; then
    rm -rf "$INSTALL_DIR"
    echo "  Deleted install directory: $INSTALL_DIR"
  else
    echo "  Kept install directory: $INSTALL_DIR"
  fi
elif [ -d "$INSTALL_DIR" ]; then
  echo "  Install directory preserved at $INSTALL_DIR (pass --purge to delete it)."
fi

echo "=== Rollback Complete ==="
