# Development Guide

This guide explains how to inspect, validate, and contribute to **Cozy MTMR Touch Bar** safely without modifying an active Touch Bar installation.

---

## 1. Repository Structure

```text
cozy-mtmr-touchbar/
├── README.md                                  # Public overview, installation, and compatibility status
├── LICENSE                                    # MIT License + upstream MTMR attribution
├── .gitignore                                 # Excludes caches, logs, binaries, backups, local configs
├── install.sh                                 # Safe, flag-driven installer with backups & confirmation
├── uninstall.sh                               # Clean rollback & uninstaller
├── config.default.json                        # Portable default configuration
├── presets/                                   # Modular MTMR JSON fragments (__HOME__ placeholders)
│   ├── 01-system.json
│   ├── 02-active-app.json
│   ├── 02-app-switcher.json
│   ├── 02-cozy-world.json
│   ├── 03-shortcuts.json
│   ├── 04-ai-agent.json
│   └── 05-music.json
├── hub/
│   └── mtmr-hub.swift                         # Native Swift event daemon & CLI
├── mtmr-patch/
│   ├── mtmr-v0.29-cozy-world.patch            # Minimal unified diff against Toxblh/MTMR v0.29
│   ├── CozyPixelWorldBarItem.swift            # Custom native Cozy Pixel World widget
│   └── build-mtmr.sh                          # Portable CLT-only compiler for patched MTMR v0.29
├── cozy-world/
│   ├── world.json                             # Runtime scene & animal parameters
│   ├── assets/                                # 104 deterministic 16-bit RGBA PNG sprites
│   └── scripts/
│       ├── generate-assets.py                 # Environment, sky, effects & Cat generator
│       └── generate-animals.py                # Rabbit, Bird, Hedgehog, Fox & grass generator
├── scripts/
│   ├── build-preset.py                        # Composes enabled presets into MTMR items.json
│   └── ai-action.sh                           # Focus / cycle active AI agent app
├── hooks/                                     # Optional observe-only AI agent integrations
│   ├── agent-event.sh
│   ├── antigravity-hook.sh
│   ├── opencode-plugin.js
│   └── codex-hook.sh
├── templates/
│   └── com.cozytouchbar.mtmr-hub.plist.tmpl   # LaunchAgent template (__HOME__ placeholders)
└── docs/
    ├── ARCHITECTURE.md
    ├── CUSTOMIZATION.md
    ├── TROUBLESHOOTING.md
    └── DEVELOPMENT.md
```

---

## 2. Upstream MTMR Reference & Architecture Notes

- **Upstream Repository:** `https://github.com/Toxblh/MTMR`
- **Pinned Version / Commit:** tag `v0.29`, commit `6c58d0bfc51bcdac2c47730136771822bc95c465`
- **Minimum Deployment Target:** macOS `12.0`

### Architecture-Aware Build Design (`x86_64` and `arm64`)
Future local builds (to be automated in the installer phase) must detect the host architecture dynamically rather than hardcoding `x86_64`:

```bash
ARCH="$(uname -m)"                # x86_64 on Intel, arm64 on Apple Silicon
TARGET="${ARCH}-apple-macos12.0"
```

- **Verified:** `x86_64-apple-macos12.0` on Intel MacBook Pro running macOS 14.8.9 using Xcode Command Line Tools (`clang` + `swiftc`).
- **Unverified:** `arm64-apple-macos12.0` compilation and runtime execution on Apple Silicon Touch Bar MacBook Pros (13" M1/M2), and universal (`lipo`) binaries. Do not claim `arm64` or universal compatibility until compiled and verified on Apple Silicon hardware.

---

## 3. Safe Local Validation Commands

All commands below run purely in memory or inside temporary `/tmp` directories and **never** modify `~/.config/mtmr-touchbar/`, `/Applications/MTMR.app`, `~/Library/Application Support/MTMR/`, or `~/Library/LaunchAgents/`.

### Test Installer & Uninstaller in a Fully Isolated Temporary Sandbox
```bash
SANDBOX="$(mktemp -d /tmp/cozy-sandbox.XXXXXX)"
HOME="$SANDBOX/home" ./install.sh \
  --yes --no-launch \
  --install-dir "$SANDBOX/install" \
  --mtmr-app "$SANDBOX/MTMR.app" \
  --mtmr-config-dir "$SANDBOX/mtmr-config" \
  --launch-agents-dir "$SANDBOX/LaunchAgents" \
  --no-cozy-world
HOME="$SANDBOX/home" ./uninstall.sh \
  --yes --no-launch --purge \
  --install-dir "$SANDBOX/install" \
  --mtmr-app "$SANDBOX/MTMR.app" \
  --mtmr-config-dir "$SANDBOX/mtmr-config" \
  --launch-agents-dir "$SANDBOX/LaunchAgents"
rm -rf "$SANDBOX"
```

### Validate the MTMR `v0.29` Patch in a Temporary Checkout
```bash
TMP_MTMR="$(mktemp -d /tmp/mtmr-patch-check.XXXXXX)"
git clone --depth 1 --branch v0.29 https://github.com/Toxblh/MTMR.git "$TMP_MTMR"
git -C "$TMP_MTMR" rev-parse HEAD   # Expect: 6c58d0bfc51bcdac2c47730136771822bc95c465
git -C "$TMP_MTMR" apply --check "$PWD/mtmr-patch/mtmr-v0.29-cozy-world.patch"
git -C "$TMP_MTMR" apply "$PWD/mtmr-patch/mtmr-v0.29-cozy-world.patch"
cp "$PWD/mtmr-patch/CozyPixelWorldBarItem.swift" "$TMP_MTMR/MTMR/Widgets/"
git -C "$TMP_MTMR" status --short
rm -rf "$TMP_MTMR"
```

### Typecheck `hub/mtmr-hub.swift` (Without Emitting a Binary)
```bash
/usr/bin/swiftc -typecheck -framework Cocoa -framework Foundation hub/mtmr-hub.swift
```

### Validate Modular Preset Composition (`--dry-run`)
```bash
python3 scripts/build-preset.py \
  --base-dir "$PWD" \
  --config "$PWD/config.default.json" \
  --presets-dir "$PWD/presets" \
  --install-home "/Users/example" \
  --dry-run
```

### Validate JSON Syntax Across All Config & Preset Files
```bash
python3 -c '
import json, pathlib
for p in [pathlib.Path("config.default.json"), pathlib.Path("cozy-world/world.json"), *sorted(pathlib.Path("presets").glob("*.json"))]:
    json.loads(p.read_text(encoding="utf-8"))
    print("OK:", p)
'
```

### Regenerate Pixel-Art Assets in a Temporary Directory & Diff
```bash
TMP_ASSETS="$(mktemp -d /tmp/cozy-assets-check.XXXXXX)"
python3 cozy-world/scripts/generate-assets.py --output-dir "$TMP_ASSETS"
python3 cozy-world/scripts/generate-animals.py --output-dir "$TMP_ASSETS"
diff -rq cozy-world/assets "$TMP_ASSETS"
rm -rf "$TMP_ASSETS"
```

---

## 4. Contributing Safely

1. Never develop directly inside an active `~/.config/mtmr-touchbar/` directory.
2. Never commit personal paths (`/Users/<username>/...`), runtime caches (`cache/`), local logs (`*.log`), compiled binaries (`bin/`, `*.app/`), or personal backups (`backups/`).
3. Keep `mtmr-patch/mtmr-v0.29-cozy-world.patch` strictly minimal — avoid formatting edits or unrelated changes to upstream MTMR files.
4. Keep all AI integrations opt-in and observe-only; never automatically edit global user hook files in development scripts.
5. Clearly distinguish verified hardware/OS test results from unverified configurations in PRs and documentation.
