# Cozy MTMR Touch Bar

An experimental community customization for [MTMR (My TouchBar. My Rules)](https://github.com/Toxblh/MTMR) that combines a native Swift utility daemon (`mtmr-hub`) with a custom animated 16-bit pixel-art Touch Bar environment (**Cozy Pixel World**) and a **Dynamic App Switcher**.

> [!NOTE]
> **Experimental Community Customization:** Cozy MTMR Touch Bar patches upstream [MTMR `v0.29`](https://github.com/Toxblh/MTMR/releases/tag/v0.29) locally via Xcode Command Line Tools. Always preview with `./install.sh --dry-run` first; the installer backs up your stock `MTMR.app` and `items.json` and asks for explicit confirmation before replacing `/Applications/MTMR.app`.

---

## Preview

### Active Workspace, AI Status, System Controls & Empty-Desktop Transition
*Composite UI preview rendered from the repository's preset layout, SF Symbols, `mtmr-hub` indicator styling, and Cozy Pixel World sprites:*

![Active Workspace, Browser, and Empty Desktop Touch Bar States](docs/assets/active-touchbar-preview.png)

### Cozy Pixel World — Time-of-Day Touch Bar Panorama
*Rendered directly from the repository's 104 pixel-art sprites and `CozyPixelWorldBarItem.swift` `720×30` layout across Morning, Afternoon, Evening, and Night atmospheres:*

![Cozy Pixel World Touch Bar Panorama](docs/assets/cozy-world-touchbar-preview.png)

### Five Animated Village Animals
*Cat, Rabbit, Bird, Hedgehog, and Fox animation states (rendered directly from `cozy-world/assets/`):*

![Five Animated Village Animals Lineup](docs/assets/animals-lineup.png)

---

## Features

### Dynamic App Switcher
- Displays currently running, user-facing (`.regular`) macOS applications in the left Touch Bar zone (up to 5 visible slots plus an overflow pagination chevron).
- Renders cached `@2x` macOS application icons with a subtle native white pill underline for the active app and muted opacity for background apps.
- Uses a stable visible slot window backed by MRU ordering to avoid icon jumping when switching between visible apps.
- Excludes Finder (`com.apple.finder`), MTMR, and system login/security agents. When no eligible non-Finder apps are running, the App Switcher hides automatically and Cozy Pixel World appears.

### Cozy Pixel World
- A custom native MTMR widget (`"type": "cozyPixelWorld"`) rendered at 10 FPS with crisp nearest-neighbor pixel art across 6 visual layers:
  1. Sky gradient, twinkling stars, moving sun/moon arc, and drifting clouds.
  2. Parallax far and near hills.
  3. Village cottages, glowing evening/night windows, rising chimney smoke, fences, swaying trees, and flowers.
  4. Ground tiles.
  5. Five animated animals + subtle foreground grass tufts.
  6. Contextual ambient effects (night fireflies, daytime drifting leaves and butterflies, and optional rain/snow weather).
- Smoothly transitions atmosphere across 8 hourly keyframes (night, dawn, morning, afternoon, golden hour, dusk, and twilight) using cosine interpolation, or accepts a manual `timeOverride`.
- Automatically stops its animation timer (**0% CPU**) whenever any eligible app is running or when the Mac sleeps.

### Five Animated Animals
All five animals run independent state machines with occasional social encounters managed by `AnimalInteractionCoordinator` and respond gently to direct Touch Bar taps:
1. **Cat** — `idle`, `walking`, `sleeping`, `stretching`, `lookingAround`, `playing`, `randomIdle`
2. **Rabbit** — `idle`, `hopping`, `eating`, `lookingAround`, `resting`, `interacting`
3. **Bird** — `perching`, `lookingAround`, `takingOff`, `flying`, `landing`
4. **Hedgehog** — `idle`, `walking`, `sniffing`, `curling`, `curled`, `uncurling`
5. **Fox** — `idle`, `walking`, `sitting`, `lookingAround`, `sleeping`

### System Controls
- Persistent right-aligned system controls powered by native MTMR items and monochrome SF Symbols:
  - Display brightness popover slider
  - Keyboard backlight brightness popover slider
  - Volume + mute popover slider
  - Battery percentage indicator
  - 24-hour clock (`HH:mm`)

### Music Controls
- Center-zone Now Playing pill powered by `mtmr-hub` (`MediaRemote.framework` push notifications) showing track title and artist.
- Supports single-tap play/pause, double-tap next track, and configurable long-tap to open the active or configured media application.
- Defaults to monitoring any active media player (`onlyYtmRs: false`), while preserving optional `ytm-rs` filtering and contextual media shortcuts for Apple Music, Spotify, and `ytm-rs`.

### Application-Specific Shortcuts
- Contextual center-zone buttons via MTMR's native `matchAppId` for browsers (Safari, Chrome, Firefox), terminals (Terminal, iTerm2), VS Code, Antigravity, and media players.

### Optional AI Agent Integrations
- Opt-in center-zone status pill (`modules.aiAgents: false` by default) displaying priority-ranked states (`NEEDS APPROVAL`, `WAITING`, `EXECUTING`, `THINKING`, `ERROR`, `COMPLETED`) with tap-to-focus and long-press-to-cycle.
- Includes optional, observe-only hook adapters under [`hooks/`](hooks/) for Antigravity, OpenCode, Codex CLI, and any custom local script via `hooks/agent-event.sh`.
- **The core Touch Bar experience works completely without any AI tools installed.**

---

## Compatibility Status

| Platform / Configuration | Status | Notes |
| :--- | :--- | :--- |
| **Intel (`x86_64`) MacBook Pro with Touch Bar, macOS 14 (Sonoma)** | **Verified** | Tested on macOS 14.8.9 with patched MTMR `v0.29` (build 461) |
| **Apple Silicon (`arm64`) MacBook Pro with Touch Bar (13" M1/M2)** | **Unverified** | Source avoids hardcoded `x86_64` assumptions, but compilation and runtime behavior have not yet been tested on `arm64` |
| **macOS 12 (Monterey) / macOS 13 (Ventura)** | **Unverified** | Matches MTMR `v0.29` minimum deployment target (`12.0`), not yet tested |
| **macOS 15 (Sequoia) and newer** | **Unverified** | Private `MediaRemote.framework` access for Now Playing may face stricter OS restrictions on newer macOS releases |
| **Different Touch Bar Widths (13" vs 15"/16")** | **Unverified** | `cozy-world/world.json` currently defaults to `width: 720` logical points |

---

## Prerequisites

- A MacBook Pro with a physical Touch Bar.
- macOS 12.0 or later (currently verified on macOS 14 Intel).
- Official [MTMR `v0.29`](https://github.com/Toxblh/MTMR/releases/tag/v0.29) installed in `/Applications/MTMR.app`.
- **Xcode Command Line Tools** (`xcode-select --install`) for compiling `mtmr-hub` and the patched MTMR binary locally (no full `Xcode.app` required).
- **Python 3** (standard library only; no third-party pip packages required).
- **macOS Accessibility permission** for MTMR (required for contextual `keyCombo` shortcuts and media `hidKey` actions).

---

## Installation

1. **Clone this repository:**
   ```bash
   git clone https://github.com/myy-hygge/cozy-mtmr-touchbar.git
   cd cozy-mtmr-touchbar
   ```

2. **Preview the installation without changing anything:**
   ```bash
   ./install.sh --dry-run
   ```

3. **Install Cozy MTMR Touch Bar (core experience: App Switcher + Cozy Pixel World + System + Music + Shortcuts):**
   ```bash
   ./install.sh
   ```
   The installer will:
   - Copy presets, pixel-art assets, scripts, and hub source into `~/.config/mtmr-touchbar/`.
   - Compile `mtmr-hub` natively for your Mac's architecture.
   - Back up your existing `/Applications/MTMR.app` and `~/Library/Application Support/MTMR/items.json`.
   - Clone upstream MTMR `v0.29`, apply `mtmr-patch/mtmr-v0.29-cozy-world.patch`, compile and ad-hoc sign a staged build, and ask for explicit confirmation before replacing `/Applications/MTMR.app`.
   - Disable MTMR's Sparkle automatic update checks so stock updates do not overwrite the patched build.
   - Install and start the `com.cozytouchbar.mtmr-hub` LaunchAgent and activate your Touch Bar preset.

4. **Grant Accessibility permission:**
   - Open **System Settings → Privacy & Security → Accessibility** and enable **MTMR**.
   - If **MTMR** was already listed before patching, remove it with `–` and re-add `/Applications/MTMR.app` (ad-hoc signing changes the app's code signature hash).

### Optional Installer Flags

| Flag | Purpose |
| :--- | :--- |
| `--no-cozy-world` | Keep stock `/Applications/MTMR.app` (installs App Switcher, System, Music, and Shortcuts without Cozy Pixel World) |
| `--music-app <BUNDLE_ID>` | Set a fixed app for music pill long-tap (e.g., `com.apple.Music`, `com.spotify.client`, `io.github.grapedjuice.ytm-rs`) |
| `--ytm-rs-only` | Filter Now Playing strictly to `ytm-rs` and set long-tap to `io.github.grapedjuice.ytm-rs` |
| `--with-antigravity` | Opt-in: enable AI status and merge hook into `~/.gemini/config/hooks.json` (preserves other hooks) |
| `--with-opencode` | Opt-in: enable AI status and symlink `~/.config/opencode/plugins/mtmr-status.js` |
| `--with-codex` | Opt-in: enable Codex provider and print the `~/.codex/config.toml` `notify` line |
| `--yes` | Skip interactive confirmation prompts |

### Verification
```bash
launchctl print "gui/$(id -u)/com.cozytouchbar.mtmr-hub" | head -n 20
cat ~/.config/mtmr-touchbar/cache/switcher/slots.json
```
Close or minimize all non-Finder apps to verify Cozy Pixel World appears; open any app to confirm the Dynamic App Switcher returns.

### Rollback & Uninstallation
```bash
# Preview rollback actions first
./uninstall.sh --dry-run

# Restore stock MTMR.app, restore original items.json, unload LaunchAgent, and clean managed hooks
./uninstall.sh

# Optional: also delete ~/.config/mtmr-touchbar/ after rollback
./uninstall.sh --purge
```

---

## Documentation

- [Architecture Overview](docs/ARCHITECTURE.md) — Component interactions, startup flow, IPC, Cozy Pixel World renderer, and Mermaid diagram.
- [Customization Guide](docs/CUSTOMIZATION.md) — Modules, music player configuration, app shortcuts, Cozy Pixel World tuning, and optional AI hooks.
- [Troubleshooting](docs/TROUBLESHOOTING.md) — Known limitations, Accessibility/TCC behavior after ad-hoc signing, `MediaRemote` risks, and Touch Bar width notes.
- [Development Guide](docs/DEVELOPMENT.md) — Repository layout, validating the MTMR `v0.29` patch, regenerating pixel-art assets, and safe contribution workflow.

---

## Notice & License

This is an **experimental community customization** built on top of upstream [MTMR `v0.29`](https://github.com/Toxblh/MTMR) (Copyright (c) 2018 Anton Palgunov, MIT License). Original source code, scripts, configurations, and generated pixel-art assets in this repository are licensed under the MIT License. See [`LICENSE`](LICENSE) for full license text and upstream attribution.
