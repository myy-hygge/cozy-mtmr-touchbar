# Cozy MTMR Touch Bar

An experimental community customization for [MTMR (My TouchBar. My Rules)](https://github.com/Toxblh/MTMR) that combines a native Swift utility daemon (`mtmr-hub`) with a custom animated 16-bit pixel-art Touch Bar environment (**Cozy Pixel World**) and a **Dynamic App Switcher**.

> [!IMPORTANT]
> **Installation Not Yet Available:** This repository currently contains the packaged source code, MTMR `v0.29` patch, pixel-art assets, modular presets, and technical documentation. An automated installer and uninstaller have **not** been implemented yet. Do not overwrite an existing working MTMR installation until the installation phase is complete.

---

## Preview

*Screenshots and animated demo GIFs of Cozy Pixel World, the five animated animals, and the Dynamic App Switcher will be added here in a later release.*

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

## Prerequisites (For Future Installation)

- A MacBook Pro with a physical Touch Bar.
- macOS 12.0 or later (currently verified on macOS 14 Intel).
- Official [MTMR `v0.29`](https://github.com/Toxblh/MTMR/releases/tag/v0.29) (used as the upstream reference base for the source patch).
- **Xcode Command Line Tools** (`swiftc`, `clang`, `git`) for compiling `mtmr-hub` and the patched MTMR binary locally.
- **Python 3** (standard library only; no third-party pip packages required).
- **macOS Accessibility permission** for MTMR (required for contextual `keyCombo` shortcuts and media `hidKey` actions).

---

## Documentation

- [Architecture Overview](docs/ARCHITECTURE.md) — Component interactions, startup flow, IPC, Cozy Pixel World renderer, and Mermaid diagram.
- [Customization Guide](docs/CUSTOMIZATION.md) — Modules, music player configuration, app shortcuts, Cozy Pixel World tuning, and optional AI hooks.
- [Troubleshooting](docs/TROUBLESHOOTING.md) — Known limitations, Accessibility/TCC behavior after ad-hoc signing, `MediaRemote` risks, and Touch Bar width notes.
- [Development Guide](docs/DEVELOPMENT.md) — Repository layout, validating the MTMR `v0.29` patch, regenerating pixel-art assets, and safe contribution workflow.

---

## Notice & License

This is an **experimental community customization** built on top of upstream [MTMR `v0.29`](https://github.com/Toxblh/MTMR) (Copyright (c) 2018 Anton Palgunov, MIT License). Original source code, scripts, configurations, and generated pixel-art assets in this repository are licensed under the MIT License. See [`LICENSE`](LICENSE) for full license text and upstream attribution.
