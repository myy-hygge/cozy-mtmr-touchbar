#!/usr/bin/env bash
# Safe, reversible installer for Cozy MTMR Touch Bar.
# - Backs up existing MTMR items.json and stock MTMR.app before modifying anything.
# - Requests explicit confirmation before replacing /Applications/MTMR.app (unless --yes).
# - Compiles mtmr-hub and (optionally) patched MTMR v0.29 natively for the host CPU architecture.
# - Keeps all AI agent integrations strictly opt-in.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAUNCHAGENT_LABEL="com.cozytouchbar.mtmr-hub"
LEGACY_LABEL="com.personal.mtmr-hub"

INSTALL_DIR="$HOME/.config/mtmr-touchbar"
MTMR_APP="/Applications/MTMR.app"
MTMR_CONFIG_DIR="$HOME/Library/Application Support/MTMR"
LAUNCH_AGENTS_DIR="$HOME/Library/LaunchAgents"
UPSTREAM_SRC=""

ASSUME_YES=0
DRY_RUN=0
ENABLE_COZY_WORLD=1
WITH_ANTIGRAVITY=0
WITH_OPENCODE=0
WITH_CODEX=0
YTM_RS_ONLY=0
MUSIC_APP=""
NO_LAUNCH=0

usage() {
  cat <<'EOF'
Usage: ./install.sh [options]

Options:
  -y, --yes                  Skip interactive confirmation prompts
      --dry-run              Show all planned actions without modifying any files or processes
      --no-cozy-world        Use stock MTMR (disables Cozy Pixel World; does not patch MTMR.app)
      --with-antigravity     Opt-in: enable Antigravity AI status & merge hook into ~/.gemini/config/hooks.json
      --with-opencode        Opt-in: enable OpenCode AI status & symlink ~/.config/opencode/plugins/mtmr-status.js
      --with-codex           Opt-in: enable Codex AI status & print ~/.codex/config.toml notify snippet
      --ytm-rs-only          Restrict Now Playing pill to ytm-rs and set long-tap to io.github.grapedjuice.ytm-rs
      --music-app <BUNDLE>   Set long-tap music app bundle ID (e.g. com.apple.Music, com.spotify.client)
      --install-dir <DIR>    Installation directory (default: ~/.config/mtmr-touchbar)
      --mtmr-app <PATH>      Target MTMR.app path (default: /Applications/MTMR.app)
      --mtmr-config-dir <D>  MTMR Application Support directory (default: ~/Library/Application Support/MTMR)
      --launch-agents-dir <D> LaunchAgents directory (default: ~/Library/LaunchAgents)
      --upstream-src <DIR>   Optional local Toxblh/MTMR v0.29 git checkout (skips network clone)
      --no-launch            Do not load LaunchAgent, modify MTMR defaults, or restart MTMR (for staged testing)
  -h, --help                 Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    -y|--yes) ASSUME_YES=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    --no-cozy-world) ENABLE_COZY_WORLD=0; shift ;;
    --with-antigravity) WITH_ANTIGRAVITY=1; shift ;;
    --with-opencode) WITH_OPENCODE=1; shift ;;
    --with-codex) WITH_CODEX=1; shift ;;
    --ytm-rs-only) YTM_RS_ONLY=1; shift ;;
    --music-app) MUSIC_APP="$2"; shift 2 ;;
    --install-dir) INSTALL_DIR="$2"; shift 2 ;;
    --mtmr-app) MTMR_APP="$2"; shift 2 ;;
    --mtmr-config-dir) MTMR_CONFIG_DIR="$2"; shift 2 ;;
    --launch-agents-dir) LAUNCH_AGENTS_DIR="$2"; shift 2 ;;
    --upstream-src) UPSTREAM_SRC="$2"; shift 2 ;;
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

echo "=== Cozy MTMR Touch Bar Installer ==="

if [ "$(uname -s)" != "Darwin" ]; then
  echo "ERROR: Cozy MTMR Touch Bar requires macOS." >&2
  exit 1
fi

ARCH="$(uname -m)"
TARGET="${ARCH}-apple-macos12.0"
PLIST_DEST="$LAUNCH_AGENTS_DIR/${LAUNCHAGENT_LABEL}.plist"
STOCK_BACKUP="$INSTALL_DIR/backups/MTMR.v0.29.stock.app"

echo "  Architecture:     $ARCH ($TARGET)"
echo "  Install Dir:      $INSTALL_DIR"
echo "  MTMR App:         $MTMR_APP"
echo "  MTMR Config Dir:  $MTMR_CONFIG_DIR"
echo "  LaunchAgent:      $PLIST_DEST"
echo "  Cozy Pixel World: $([ "$ENABLE_COZY_WORLD" -eq 1 ] && echo "enabled (local patch build)" || echo "disabled (stock MTMR)")"
if [ "$ARCH" = "arm64" ]; then
  echo "  NOTE: Apple Silicon (arm64) compilation & runtime are currently experimental/unverified."
fi

# 1. Pre-flight dependency checks
REQUIRED_TOOLS=(swiftc python3 plutil codesign)
if [ "$ENABLE_COZY_WORLD" -eq 1 ]; then
  REQUIRED_TOOLS+=(clang git xcrun ditto)
fi
for tool in "${REQUIRED_TOOLS[@]}"; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "ERROR: Required tool '$tool' not found. Install Xcode Command Line Tools: xcode-select --install" >&2
    exit 1
  fi
done

if [ ! -d "$MTMR_APP/Contents" ]; then
  echo "ERROR: MTMR.app not found at: $MTMR_APP" >&2
  echo "Install official MTMR v0.29 first: https://github.com/Toxblh/MTMR/releases/tag/v0.29" >&2
  exit 1
fi

if [ "$DRY_RUN" -eq 1 ]; then
  echo ""
  echo "[dry-run] Would perform the following actions:"
  echo "  1. Copy presets, cozy-world (104 PNGs + world.json + scripts), hub source, hooks, scripts, templates, and uninstall.sh into $INSTALL_DIR"
  echo "  2. Initialize $INSTALL_DIR/config.json from config.default.json (preserving existing config.json if present) and apply CLI flags"
  echo "  3. Compile $INSTALL_DIR/hub/mtmr-hub.swift -> $INSTALL_DIR/bin/mtmr-hub ($TARGET)"
  if [ "$ENABLE_COZY_WORLD" -eq 1 ]; then
    echo "  4. Back up stock $MTMR_APP -> $STOCK_BACKUP (if not already backed up)"
    echo "  5. Build patched MTMR v0.29 in a temporary directory via mtmr-patch/build-mtmr.sh ($TARGET)"
    echo "  6. Request confirmation, replace $MTMR_APP, disable Sparkle auto-update checks, and relaunch MTMR"
  fi
  echo "  7. Render and validate $PLIST_DEST (label: $LAUNCHAGENT_LABEL)"
  [ "$WITH_ANTIGRAVITY" -eq 1 ] && echo "  8a. Merge mtmr-touchbar-status hook into $HOME/.gemini/config/hooks.json"
  [ "$WITH_OPENCODE" -eq 1 ] && echo "  8b. Symlink $HOME/.config/opencode/plugins/mtmr-status.js -> $INSTALL_DIR/hooks/opencode-plugin.js"
  [ "$WITH_CODEX" -eq 1 ] && echo "  8c. Enable Codex in config.json and print ~/.codex/config.toml notify snippet"
  echo "  9. Compose enabled presets into $MTMR_CONFIG_DIR/items.json (creating items.default.backup.json if absent)"
  [ "$NO_LAUNCH" -eq 0 ] && echo "  10. Bootstrap LaunchAgent $LAUNCHAGENT_LABEL and verify running state"
  echo "[dry-run] Complete. No changes were made."
  exit 0
fi

# 2. Install repository assets, presets, scripts, hooks, and hub source
echo ""
echo "=== 1. Installing files to $INSTALL_DIR ==="
mkdir -p \
  "$INSTALL_DIR/bin" \
  "$INSTALL_DIR/backups" \
  "$INSTALL_DIR/cache" \
  "$INSTALL_DIR/cozy-world/scripts" \
  "$INSTALL_DIR/hooks" \
  "$INSTALL_DIR/hub" \
  "$INSTALL_DIR/presets" \
  "$INSTALL_DIR/scripts" \
  "$INSTALL_DIR/templates"

cp "$REPO_DIR/presets/"*.json "$INSTALL_DIR/presets/"
cp "$REPO_DIR/cozy-world/world.json" "$INSTALL_DIR/cozy-world/world.json"
rm -rf "$INSTALL_DIR/cozy-world/assets"
cp -R "$REPO_DIR/cozy-world/assets" "$INSTALL_DIR/cozy-world/assets"
cp "$REPO_DIR/cozy-world/scripts/"*.py "$INSTALL_DIR/cozy-world/scripts/"
cp "$REPO_DIR/scripts/"* "$INSTALL_DIR/scripts/"
cp "$REPO_DIR/hooks/"* "$INSTALL_DIR/hooks/"
cp "$REPO_DIR/hub/mtmr-hub.swift" "$INSTALL_DIR/hub/mtmr-hub.swift"
cp "$REPO_DIR/templates/com.cozytouchbar.mtmr-hub.plist.tmpl" "$INSTALL_DIR/templates/"
cp "$REPO_DIR/uninstall.sh" "$INSTALL_DIR/uninstall.sh"
chmod +x \
  "$INSTALL_DIR/scripts/build-preset.py" \
  "$INSTALL_DIR/scripts/ai-action.sh" \
  "$INSTALL_DIR/cozy-world/scripts/generate-assets.py" \
  "$INSTALL_DIR/cozy-world/scripts/generate-animals.py" \
  "$INSTALL_DIR/hooks/"*.sh \
  "$INSTALL_DIR/uninstall.sh"

CONFIG_FILE="$INSTALL_DIR/config.json"
if [ ! -f "$CONFIG_FILE" ]; then
  cp "$REPO_DIR/config.default.json" "$CONFIG_FILE"
  echo "  Created default config: $CONFIG_FILE"
else
  echo "  Preserved existing config: $CONFIG_FILE"
fi

# Apply explicit CLI overrides cleanly without clobbering unrelated user settings
python3 - "$CONFIG_FILE" "$ENABLE_COZY_WORLD" "$WITH_ANTIGRAVITY" "$WITH_OPENCODE" "$WITH_CODEX" "$YTM_RS_ONLY" "$MUSIC_APP" <<'PY'
import json, sys
from pathlib import Path

cfg_path = Path(sys.argv[1])
enable_cozy = sys.argv[2] == "1"
with_agy = sys.argv[3] == "1"
with_oc = sys.argv[4] == "1"
with_codex = sys.argv[5] == "1"
ytm_only = sys.argv[6] == "1"
music_app = sys.argv[7]

data = json.loads(cfg_path.read_text(encoding="utf-8"))
modules = data.setdefault("modules", {})
music = data.setdefault("music", {})
ai = data.setdefault("aiAgents", {})
providers = ai.setdefault("providers", {})

if not enable_cozy:
    modules["cozyWorld"] = False

if with_agy or with_oc or with_codex:
    modules["aiAgents"] = True
if with_agy:
    providers.setdefault("antigravity", {"bundleId": "com.google.antigravity", "displayName": "ANTIGRAVITY"})["enabled"] = True
if with_oc:
    providers.setdefault("opencode", {"bundleId": "ai.opencode.desktop", "displayName": "OPENCODE"})["enabled"] = True
if with_codex:
    providers.setdefault("codex", {"bundleId": "com.openai.codex", "displayName": "CODEX"})["enabled"] = True

if ytm_only:
    music["onlyYtmRs"] = True
    music["longTapBundleId"] = "io.github.grapedjuice.ytm-rs"
if music_app:
    music["longTapBundleId"] = music_app

cfg_path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
PY

# 3. Compile mtmr-hub natively for host architecture
echo ""
echo "=== 2. Compiling mtmr-hub ($TARGET) ==="
HUB_TMP="$INSTALL_DIR/bin/.mtmr-hub.tmp.$$"
/usr/bin/swiftc \
  -O \
  -target "$TARGET" \
  -framework Cocoa \
  -framework Foundation \
  "$INSTALL_DIR/hub/mtmr-hub.swift" \
  -o "$HUB_TMP"
chmod +x "$HUB_TMP"
mv -f "$HUB_TMP" "$INSTALL_DIR/bin/mtmr-hub"
echo "  Built: $INSTALL_DIR/bin/mtmr-hub"

# 4. Build and install patched MTMR v0.29 (if Cozy Pixel World is enabled)
PATCHED_MTMR_INSTALLED=0
if [ "$ENABLE_COZY_WORLD" -eq 1 ]; then
  echo ""
  echo "=== 3. Building patched MTMR v0.29 with Cozy Pixel World ==="
  DONOR_APP="$MTMR_APP"
  if [ -d "$STOCK_BACKUP/Contents" ]; then
    DONOR_APP="$STOCK_BACKUP"
    echo "  Using existing stock backup: $STOCK_BACKUP"
  else
    if grep -a -q "cozyPixelWorld" "$MTMR_APP/Contents/MacOS/MTMR" 2>/dev/null; then
      echo "  NOTE: $MTMR_APP already appears patched and no stock backup exists at $STOCK_BACKUP."
    else
      ditto "$MTMR_APP" "$STOCK_BACKUP"
      DONOR_APP="$STOCK_BACKUP"
      echo "  Backed up stock MTMR.app -> $STOCK_BACKUP"
    fi
  fi

  STAGE_DIR="$(mktemp -d /tmp/cozy-mtmr-install.XXXXXX)"
  trap 'rm -rf "$STAGE_DIR"' EXIT
  STAGED_APP="$STAGE_DIR/MTMR.app"

  BUILD_ARGS=(
    --stock-app "$DONOR_APP"
    --out-app "$STAGED_APP"
    --arch "$ARCH"
  )
  if [ -n "$UPSTREAM_SRC" ]; then
    BUILD_ARGS+=(--upstream-src "$UPSTREAM_SRC")
  fi

  "$REPO_DIR/mtmr-patch/build-mtmr.sh" "${BUILD_ARGS[@]}"

  echo ""
  if confirm "Replace $MTMR_APP with the locally compiled Cozy Pixel World build?"; then
    if [ "$NO_LAUNCH" -eq 0 ]; then
      osascript -e 'tell application "MTMR" to quit' 2>/dev/null || true
      sleep 1
      pkill -x MTMR 2>/dev/null || true
    fi
    rm -rf "$MTMR_APP"
    ditto "$STAGED_APP" "$MTMR_APP"
    PATCHED_MTMR_INSTALLED=1
    echo "  Installed patched MTMR.app -> $MTMR_APP"
    if [ "$NO_LAUNCH" -eq 0 ]; then
      defaults write Toxblh.MTMR SUEnableAutomaticChecks -bool false 2>/dev/null || true
      echo "  Disabled MTMR Sparkle automatic update checks to protect patched binary."
    fi
  else
    echo "  Skipped replacing $MTMR_APP. Disabling cozyWorld in $CONFIG_FILE so stock MTMR runs cleanly."
    python3 - "$CONFIG_FILE" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
d = json.loads(p.read_text(encoding="utf-8"))
d.setdefault("modules", {})["cozyWorld"] = False
p.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
PY
  fi
fi

# 5. Optional opt-in AI agent hook integrations
if [ "$WITH_ANTIGRAVITY" -eq 1 ]; then
  echo ""
  echo "=== 4a. Registering optional Antigravity hook ==="
  AGY_HOOKS="$HOME/.gemini/config/hooks.json"
  mkdir -p "$(dirname "$AGY_HOOKS")"
  python3 - "$AGY_HOOKS" "$INSTALL_DIR/hooks/antigravity-hook.sh" <<'PY'
import json, sys
from pathlib import Path

hooks_path = Path(sys.argv[1])
cmd = sys.argv[2]

data = {}
if hooks_path.exists():
    raw = hooks_path.read_text(encoding="utf-8").strip()
    if raw:
        data = json.loads(raw)

data["mtmr-touchbar-status"] = {
    "enabled": True,
    "SessionStart": [{"type": "command", "command": cmd, "timeout": 5}],
    "PreInvocation": [{"type": "command", "command": cmd, "timeout": 5}],
    "PostToolUse": [
        {
            "matcher": "*",
            "hooks": [{"type": "command", "command": cmd, "timeout": 5}],
        }
    ],
    "PostInvocation": [{"type": "command", "command": cmd, "timeout": 5}],
    "Stop": [{"type": "command", "command": cmd, "timeout": 5}],
}
hooks_path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
print(f"  Merged mtmr-touchbar-status into {hooks_path}")
PY
fi

if [ "$WITH_OPENCODE" -eq 1 ]; then
  echo ""
  echo "=== 4b. Registering optional OpenCode plugin ==="
  OC_DIR="$HOME/.config/opencode/plugins"
  OC_LINK="$OC_DIR/mtmr-status.js"
  mkdir -p "$OC_DIR"
  if [ -e "$OC_LINK" ] && [ ! -L "$OC_LINK" ]; then
    echo "  WARN: Refusing to overwrite existing non-symlink file: $OC_LINK" >&2
  else
    ln -sfn "$INSTALL_DIR/hooks/opencode-plugin.js" "$OC_LINK"
    echo "  Symlinked: $OC_LINK -> $INSTALL_DIR/hooks/opencode-plugin.js"
  fi
fi

if [ "$WITH_CODEX" -eq 1 ]; then
  echo ""
  echo "=== 4c. Optional Codex CLI hook ==="
  echo "  Codex is enabled in $CONFIG_FILE."
  echo "  Add this line manually to ~/.codex/config.toml:"
  echo "    notify = [\"$INSTALL_DIR/hooks/codex-hook.sh\"]"
fi

# 6. Render and install LaunchAgent
echo ""
echo "=== 5. Installing LaunchAgent ($LAUNCHAGENT_LABEL) ==="
mkdir -p "$LAUNCH_AGENTS_DIR"
python3 - "$INSTALL_DIR/templates/com.cozytouchbar.mtmr-hub.plist.tmpl" "$PLIST_DEST" "$HOME" "$INSTALL_DIR" <<'PY'
import plistlib, sys
from pathlib import Path

tmpl_path = Path(sys.argv[1])
dest_path = Path(sys.argv[2])
home_str = sys.argv[3]
install_dir = sys.argv[4]
default_dir = str(Path(home_str) / ".config" / "mtmr-touchbar")

rendered = tmpl_path.read_text(encoding="utf-8")
rendered = rendered.replace("__HOME__/.config/mtmr-touchbar", install_dir)
rendered = rendered.replace("__HOME__", home_str)
plist_data = plistlib.loads(rendered.encode("utf-8"))

if install_dir != default_dir:
    env = plist_data.setdefault("EnvironmentVariables", {})
    env["MTMR_TOUCHBAR_DIR"] = install_dir

with dest_path.open("wb") as f:
    plistlib.dump(plist_data, f, fmt=plistlib.FMT_XML, sort_keys=False)
PY
plutil -lint "$PLIST_DEST"
echo "  Wrote LaunchAgent: $PLIST_DEST"

if [ "$NO_LAUNCH" -eq 0 ]; then
  if launchctl print "gui/$(id -u)/$LEGACY_LABEL" >/dev/null 2>&1; then
    echo "  NOTE: Legacy LaunchAgent '$LEGACY_LABEL' is currently loaded."
    echo "  To avoid two hub daemons running simultaneously, unload it with:"
    echo "    launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/${LEGACY_LABEL}.plist"
  fi
  launchctl bootout "gui/$(id -u)" "$PLIST_DEST" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$PLIST_DEST"
  echo "  Bootstrapped LaunchAgent: $LAUNCHAGENT_LABEL"
fi

# 7. Compose and activate MTMR items.json
echo ""
echo "=== 6. Composing MTMR preset ==="
python3 "$INSTALL_DIR/scripts/build-preset.py" \
  --base-dir "$INSTALL_DIR" \
  --config "$CONFIG_FILE" \
  --presets-dir "$INSTALL_DIR/presets" \
  --output "$MTMR_CONFIG_DIR/items.json" \
  --install-home "$HOME"

if [ "$NO_LAUNCH" -eq 0 ]; then
  if ! pgrep -x MTMR >/dev/null 2>&1; then
    open -a "$MTMR_APP"
    echo "  Launched $MTMR_APP"
  fi
fi

# 8. Post-install summary & Accessibility instructions
echo ""
echo "=== Installation Complete ==="
echo "  Config:      $CONFIG_FILE"
echo "  MTMR Preset: $MTMR_CONFIG_DIR/items.json"
echo "  LaunchAgent: $PLIST_DEST"
echo "  Uninstaller: $INSTALL_DIR/uninstall.sh"
echo ""
echo "Required Permissions:"
echo "  - Enable MTMR in System Settings -> Privacy & Security -> Accessibility"
echo "    (required for contextual keyboard shortcuts and media key taps)."
if [ "$PATCHED_MTMR_INSTALLED" -eq 1 ]; then
  echo "  - Because MTMR.app was locally compiled and ad-hoc signed, if MTMR was"
  echo "    previously listed in Accessibility, remove it with '-' and re-add $MTMR_APP."
fi
echo ""
echo "Verification:"
echo "  launchctl print gui/\$(id -u)/$LAUNCHAGENT_LABEL | head -n 20"
echo "  cat \"$INSTALL_DIR/cache/switcher/slots.json\""
