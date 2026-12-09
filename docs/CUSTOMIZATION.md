# Customization Guide

All runtime behavior is driven by plain JSON files (`config.default.json`, `presets/*.json`, and `cozy-world/world.json`).

> [!NOTE]
> The paths below reference the installation directory (`$MTMR_TOUCHBAR_DIR`, defaulting to `~/.config/mtmr-touchbar`). After editing `config.json` modules, run `~/.config/mtmr-touchbar/scripts/build-preset.py` to hot-reload MTMR in-place.

---

## 1. Master Configuration (`config.default.json`)

Copy `config.default.json` to your configuration file (`config.json` in your install directory) and toggle features as needed:

```json
{
  "version": 1,
  "modules": {
    "system": true,
    "cozyWorld": true,
    "appSwitcher": true,
    "activeApp": false,
    "shortcuts": true,
    "aiAgents": false,
    "music": true
  },
  "appSwitcher": {
    "maxVisibleApps": 5
  },
  "music": {
    "showInBackground": true,
    "onlyYtmRs": false,
    "longTapBundleId": "",
    "maxTitleLength": 26
  }
}
```

### Module Flags (`modules`)

| Flag | Preset Fragment | Default | Description |
| :--- | :--- | :---: | :--- |
| `system` | `presets/01-system.json` | `true` | Brightness, keyboard backlight, volume/mute, battery, clock |
| `cozyWorld` | `presets/02-cozy-world.json` | `true` | Native animated pixel-art environment (requires patched MTMR `v0.29`) |
| `appSwitcher` | `presets/02-app-switcher.json` | `true` | Left-zone dynamic running-app icon switcher (up to 5 slots + overflow) |
| `activeApp` | `presets/02-active-app.json` | `false` | Optional legacy single active-app icon + name pill |
| `shortcuts` | `presets/03-shortcuts.json` | `true` | Contextual per-app `matchAppId` buttons |
| `aiAgents` | `presets/04-ai-agent.json` | `false` | Optional center-zone AI agent activity pill |
| `music` | `presets/05-music.json` | `true` | Center-zone Now Playing pill + tap/long-tap controls |

After changing `modules` in a configured installation, re-run `scripts/build-preset.py` to regenerate `items.json` in-place (triggering MTMR hot-reload). Changes to `appSwitcher`, `music`, and `aiAgents` sub-keys are read dynamically by `mtmr-hub` without recompiling.

---

## 2. Music Controls & Media Application Target

By default, Cozy MTMR Touch Bar works with **any** media application reported by macOS `MediaRemote`:

- **`music.onlyYtmRs`** (`false` by default):
  - `false`: Displays Now Playing info from any active media player (e.g., Apple Music, Spotify, `ytm-rs`, browsers).
  - `true`: Restricts the widget strictly to `io.github.grapedjuice.ytm-rs` (preserving the original author setup).
- **`music.longTapBundleId`** (`""` by default):
  - `""` (empty): Long-tapping the Now Playing pill dynamically opens whichever media app is currently playing (via `cache/music-current.json`).
  - Set to any macOS bundle identifier to always open a specific player on long-tap, for example:
    - Apple Music: `"com.apple.Music"`
    - Spotify: `"com.spotify.client"`
    - YouTube Music (`ytm-rs`): `"io.github.grapedjuice.ytm-rs"`
- **`music.showInBackground`** (`true` by default): When `false`, the pill only shows while the active media app is frontmost.
- **`music.maxTitleLength`** (`26` by default): Maximum character length of `"Title — Artist"` before truncating with `…`.

---

## 3. Application-Specific Shortcuts (`presets/03-shortcuts.json`)

Contextual buttons use MTMR's native `matchAppId` regex matching and monochrome SF Symbols (`"image": { "systemName": "..." }`). Included groups:

- **Browsers** (`Safari`, `Chrome`, `Firefox`): Previous tab, next tab, new tab, close tab.
- **Terminals** (`Terminal`, `iTerm2`): New tab, clear screen (`Cmd+K`), new window.
- **VS Code** (`com.microsoft.VSCode`): Toggle terminal, Command Palette, Find in Files, Source Control.
- **Antigravity** (`com.google.antigravity`): Toggle terminal, Command Palette, Find in Files, Right Sidebar.
- **Media Players** (`ytm-rs`, `Apple Music`, `Spotify`): Native MTMR `previous`, `play`, and `next` controls.

To add shortcuts for another app:
1. Find its bundle identifier:
   ```bash
   defaults read "/Applications/YourApp.app/Contents/Info.plist" CFBundleIdentifier
   ```
2. Append entries to `presets/03-shortcuts.json` with `"matchAppId": "^com\\.example\\.YourApp$"`.
3. Rebuild `items.json` with `scripts/build-preset.py`.

---

## 4. Cozy Pixel World (`cozy-world/world.json`)

`CozyPixelWorldBarItem` reloads `world.json` automatically whenever its modification timestamp changes:

```json
{
  "version": 1,
  "width": 720,
  "height": 30,
  "fps": 10,
  "weather": "clear",
  "timeOverride": null,
  "layers": {
    "cloudSpeedMin": 1.2,
    "cloudSpeedMax": 2.6,
    "hillParallaxFactor": 0.14,
    "windowGlowPeriod": 2.6,
    "foliageSwayPeriod": 1.9,
    "smokeInterval": 1.5
  },
  "cat": {
    "walkSpeed": 12.0,
    "minX": 30,
    "maxX": 678,
    "groundY": 25
  },
  "effects": {
    "maxFireflies": 10,
    "maxLeaves": 5,
    "maxButterflies": 3,
    "maxWeatherParticles": 32
  }
}
```

### Key Options
- **`width` (`720` default):** Logical pixel width of the panoramic Touch Bar canvas.
  - **Current Assumption:** `720` logical points is tuned for a Touch Bar where the left App Switcher is hidden and the right system controls occupy the remaining space. On narrower Touch Bars (such as 13" MacBook Pro models with a physical Escape key or an expanded Control Strip), `720` may need to be reduced (for example `560`–`640`) along with proportionally reducing `cat.maxX` so the Cat stays within the visible canvas.
  - **Future Width Customization Plan:** Dynamic layout fitting or per-model width presets should be validated on 13", 15", and 16" Touch Bar hardware before changing the default.
- **`fps` (`10` default):** Frame rate of the pixel-art animation timer.
- **`weather`:** `"clear"`, `"rain"`, or `"snow"`.
- **`timeOverride`:** `null` (follows local system clock with smooth transitions across 24 hours) or `"morning"`, `"afternoon"`, `"evening"`, `"night"`.
- **`forceVisible`** *(optional boolean, omitted by default)*: Setting `"forceVisible": true` keeps Cozy Pixel World visible even when non-Finder apps are running (useful for previewing/debugging).

---

## 5. Optional AI Agent Integrations (`hooks/`)

AI integrations are **disabled by default** (`modules.aiAgents: false` and all providers `enabled: false`). Nothing in this repository modifies global AI tool configs automatically.

To opt in once installed:
1. Enable `"aiAgents": true` in `modules` and set the desired provider to `"enabled": true` in `config.json`.
2. Rebuild `items.json` via `scripts/build-preset.py`.
3. Wire your preferred observe-only adapter:
   - **Generic / Custom Agent:** Invoke `hooks/agent-event.sh <agent_id> <STATE> [bundle_id] [DISPLAY_NAME] [detail]`. Supported states: `NEEDS APPROVAL`, `WAITING FOR INPUT`, `EXECUTING`, `THINKING`, `ERROR`, `COMPLETED`, `IDLE`.
   - **Antigravity:** Merge `hooks/antigravity-hook.sh` into `~/.gemini/config/hooks.json` for `SessionStart`, `PreInvocation`, `PostToolUse`, `PostInvocation`, and `Stop` (preserving any existing hooks).
   - **OpenCode:** Symlink `hooks/opencode-plugin.js` into `~/.config/opencode/plugins/mtmr-status.js` and restart OpenCode.
   - **Codex CLI:** Configure `notify = ["<path-to>/hooks/codex-hook.sh"]` in `~/.codex/config.toml`.
