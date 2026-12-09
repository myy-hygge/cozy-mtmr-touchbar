# Architecture Overview

Cozy MTMR Touch Bar combines a minimal source patch to **MTMR `v0.29`** with a standalone compiled Swift event daemon (`mtmr-hub`) and lock-free atomic file IPC.

---

## System Diagram

```mermaid
flowchart TD
    subgraph Startup["Startup & Process Lifecycle"]
        LA["launchd (LaunchAgent)\ncom.cozytouchbar.mtmr-hub"] --> HUB["mtmr-hub (Swift Daemon)"]
        LOGIN["macOS Login / User Launch"] --> MTMR["Patched MTMR.app (v0.29 + cozyPixelWorld)"]
    end

    subgraph EventSources["Event Sources"]
        WS["NSWorkspace Notifications\n(Launch / Terminate / Activate / Hide / Wake)"]
        MR["Private MediaRemote.framework\n(Now Playing Push Notifications)"]
        HOOKS["Optional AI Hooks\n(Antigravity / OpenCode / Codex / agent-event.sh)"]
    end

    WS --> HUB
    MR --> HUB
    HOOKS -->|"Atomic rename()"| AGDIR["cache/agents/*.json"]
    AGDIR -->|"DispatchSource O_EVTONLY"| HUB

    subgraph CacheIPC["Atomic File IPC ($MTMR_TOUCHBAR_DIR/cache/)"]
        SW["switcher/slot-0..4.json\nmore.json + slots.json + @2x PNGs"]
        AI["ai-status.json\nai-current.json"]
        MU["music-status.json\nmusic-current.json"]
    end

    HUB --> SW
    HUB --> AI
    HUB --> MU

    subgraph MTMRRuntime["Patched MTMR.app Runtime"]
        ITEMS["~/Library/Application Support/MTMR/items.json"] -->|"O_EVTONLY hot-reload"| TBC["TouchBarController"]
        TBC -->|"shellScriptTitledButton (/bin/cat)"| CacheIPC
        WS -->|"App launch / terminate / activate"| TBC
        TBC -->|"CozyPixelWorldBarItem.shouldShow()"| CPW["CozyPixelWorldBarItem\n(6-layer CGContext @ 10 FPS)"]
        ASSETS["cozy-world/assets/ (104 PNGs)\n+ cozy-world/world.json"] --> CPW
    end

    TBC -->|"Tap: --activate-slot / --switcher-next-page"| HUB
    TBC -->|"Long-tap: --open-music-app"| HUB
    TBC -->|"Tap/Long-tap: focus / cycle"| AIACT["scripts/ai-action.sh"]
```

---

## 1. Patched MTMR Architecture (`mtmr-patch/`)

Cozy Pixel World requires native `NSView` rendering inside the Touch Bar, which stock MTMR JSON widgets cannot provide at 10 FPS with pixel-crisp sprite compositing. Rather than forking the entire upstream repository, this project tracks a minimal patch against upstream **MTMR `v0.29`** (`6c58d0bfc51bcdac2c47730136771822bc95c465`):

- **`MTMR/ItemsParsing.swift` (+5 lines):** Registers the `"cozyPixelWorld"` `ItemType` case and JSON decoder entry.
- **`MTMR/TouchBarController.swift` (+24 / -4 lines):**
  - Maps `.cozyPixelWorld` to item identifier prefix `"com.toxblh.mtmr.cozyPixelWorld."`.
  - Enables MTMR's balanced center layout when `cozyPixelWorld` is visible.
  - Captures `lastTerminatedApp` on `NSWorkspace.didTerminateApplicationNotification` so empty-state evaluation does not race with a terminating process still present in `runningApplications`.
  - Calls `CozyPixelWorldBarItem.shouldShow(excluding: lastTerminatedApp)` in `createItems()` to mount or unmount the widget cleanly.
- **`MTMR/Widgets/CozyPixelWorldBarItem.swift` (2,191 lines):** Self-contained `NSCustomTouchBarItem` + `NSView` pixel-art renderer, atmosphere engine, sprite atlas, five animal controllers, and interaction coordinator.

---

## 2. The `mtmr-hub` Swift Daemon (`hub/mtmr-hub.swift`)

`mtmr-hub` is a single-file, zero-external-dependency Swift executable compiled against `Cocoa` and `Foundation`. It runs in two modes:

1. **Background Daemon Mode** (no CLI action flags, managed by `launchd`):
   - Calls `NSApplication.shared.setActivationPolicy(.prohibited)` so no Dock icon appears.
   - Runs three event-driven monitors on `RunLoop.main`:
     - `WorkspaceAppMonitor` — Dynamic App Switcher & optional legacy Active App pill.
     - `AIAgentMonitor` — Priority-ranked AI agent status aggregator.
     - `MusicMonitor` — Now Playing metadata monitor via `MediaRemote.framework`.
   - Resolves base storage via `$MTMR_TOUCHBAR_DIR` or `~/.config/mtmr-touchbar`.

2. **Fast CLI Action Modes** (invoked directly by MTMR button taps; exit immediately without starting a second daemon):
   - `--activate-slot <0..4>` — Reads `cache/switcher/slots.json` and focuses the running `NSRunningApplication` by PID (falling back to bundle ID). Never relaunches closed apps.
   - `--switcher-next-page` — Atomically writes a timestamp to `cache/switcher/.page`, waking the daemon's `O_EVTONLY` directory watcher to advance pagination.
   - `--open-music-app` — Opens `music.longTapBundleId` from `config.json`, or falls back to the currently playing client recorded in `cache/music-current.json`.
   - `--once` — Performs a single synchronous refresh of all caches and exits.

---

## 3. Atomic File-Based IPC

All communication between hooks, `mtmr-hub`, and MTMR uses **atomic temporary-file writes + POSIX `rename()`** under `$MTMR_TOUCHBAR_DIR/cache/`:

- Writers write to `.<filename>.tmp.<pid>.<rand>` and call `rename()`, preventing MTMR or `mtmr-hub` from ever reading half-written JSON or PNG files.
- `mtmr-hub` watches `cache/switcher/` and `cache/agents/` with `DispatchSource.makeFileSystemObjectSource` (`O_EVTONLY`) rather than busy-polling.
- MTMR's `shellScriptTitledButton` items read tiny pre-rendered JSON cache files via `/bin/cat ... 2>/dev/null || true` every `0.75s`–`1.0s`.
- `scripts/build-preset.py` writes `~/Library/Application Support/MTMR/items.json` **in-place** (preserving the inode) so MTMR's own `O_EVTONLY` file watcher triggers automatic hot-reload.

---

## 4. Dynamic App Switcher (`WorkspaceAppMonitor` & `IconCache`)

- Listens to `NSWorkspace` launch, terminate, activate, hide, and wake notifications.
- Filters `NSWorkspace.shared.runningApplications` to `activationPolicy == .regular`, excluding:
  - `com.apple.finder`
  - `Toxblh.MTMR`
  - `com.apple.loginwindow`
  - `com.apple.SecurityAgent`
  - `com.apple.UserNotificationCenter`
- Maintains both an MRU list and a stable page-0 `visibleWindow` (up to `appSwitcher.maxVisibleApps`, max 5 hardware slots). If an activated app is already in `visibleWindow`, it keeps its slot position instead of jumping.
- `IconCache` renders and caches `48×48` (`24pt @2x`) PNG icons under `cache/icons/switcher/`:
  - **Active (`*.active.png`):** 100% opacity + centered native white rounded pill underline (`20×4 px`).
  - **Inactive (`*.inactive.png`):** 72% opacity, no underline, identical icon bounds (zero vertical shift).
- When running app count exceeds `maxVisibleApps`, `cache/switcher/more.json` renders a `chevron.right` / `chevron.left` pagination button; otherwise it is empty.
- When **zero** eligible non-Finder apps are running, all `slot-0..4.json` and `more.json` files are written empty, hiding the App Switcher completely.

---

## 5. Cozy Pixel World Rendering Engine (`CozyPixelWorldBarItem.swift`)

### Visibility Gate & Zero Idle CPU
`CozyPixelWorldBarItem.shouldShow(excluding:)` applies the exact same `.regular` + Finder-exclusion logic as `WorkspaceAppMonitor`. When any eligible non-Finder app is running (or the system sleeps), the item hides and invalidates its `Timer`, consuming **0% CPU**. When only Finder (and excluded system agents) remain, `CozyPixelWorldBarItem` fades in (`0.18s`) and starts its 10 FPS animation loop.

### Continuous Time-of-Day Atmosphere
`AtmospherePalette.forHour(_:)` smoothly interpolates across **8 hourly keyframes** (`00:00`, `05:00`, `07:30`, `13:30`, `16:45`, `18:30`, `20:15`, `24:00`) using cosine easing (`(1 - cos(t * pi)) * 0.5`). Each keyframe controls sky top/bottom gradients, far/near hill tints, cloud tint, ambient dim/wash, window glow intensity, star alpha, sun/moon celestial arc progress, and animal sleep bias.

### Six-Layer Nearest-Neighbor Renderer
`CozyPixelWorldView` preloads all 104 PNG sprites once into `CozySpriteAtlas` (`[String: CGImage]`) and renders onto a flipped `CGContext` with `interpolationQuality = .none` across 6 depth layers:
1. **Sky:** Vertical gradient, twinkling stars (night), sun or moon on a parabolic arc, and 7 drifting multi-size clouds.
2. **Hills:** Tiled, tinted far and near hills with subtle parallax linked to camera drift.
3. **Village:** Cottages with warm evening/night window glow, rising chimney smoke puffs, fences, swaying oak/pine trees, and flowers.
4. **Ground:** Tiled pixel ground strip along the bottom edge.
5. **Animals & Foreground Depth:** Fox, Rabbit, Cat, foreground Hedgehog, overlapping foreground grass tips, Bird (dynamically layered behind canopy or in foreground air/fence), and floating sleep `Z` particles.
6. **Ambient Effects:** Pulsing night fireflies, daytime drifting leaves and butterflies, and optional rain/snow drops when configured in `world.json`.

### Five Animal State Machines & Social Coordinator
Each animal runs an independent controller with distinct territory, sprites, and state transitions:
- **Cat (`PixelCatController`):** Central village green — `idle`, `walking`, `sleeping`, `stretching`, `lookingAround`, `playing`, `randomIdle`. Reacts to nearby butterflies/leaves.
- **Rabbit (`RabbitController`):** West garden meadow — `idle`, `hopping` (parabolic `yOffset` jump arc), `eating`, `lookingAround`, `resting`, `interacting`.
- **Bird (`BirdController`):** Canopy, roofs, fences, and low meadow — `perching`, `lookingAround`, `takingOff`, `flying`, `landing`.
- **Hedgehog (`HedgehogController`):** West foreground flowers & fencing — `idle`, `walking`, `sniffing`, `curling`, `curled`, `uncurling`.
- **Fox (`FoxController`):** East village near trees — `idle`, `walking`, `sitting`, `lookingAround`, `sleeping`.

`AnimalInteractionCoordinator` schedules occasional natural pair encounters (`catAndRabbit`, `catAndBird`, `rabbitAndHedgehog`, `foxAndCat`) separated by a 16–30 second cooldown. Direct Touch Bar taps (`NSClickGestureRecognizer`) locate the nearest animal and trigger its `handleUserTap()` reaction.

---

## 6. AI Activity Pipeline (Optional)

- External observe-only hooks write JSON records (`agent`, `state`, `bundleId`, `displayName`, `detail`, `updatedAt`) atomically to `cache/agents/<agent>.json`.
- `AIAgentMonitor` wakes via `O_EVTONLY`, filters disabled providers and expired records (`completedDisplaySeconds`, `errorDisplaySeconds`, `staleActiveSeconds`), and ranks active agents by priority:
  1. `NEEDS APPROVAL` / `WAITING FOR INPUT` (amber ANSI)
  2. `EXECUTING` / `THINKING`
  3. `ERROR` (red ANSI)
  4. `COMPLETED` (green ANSI)
- Writes `cache/ai-status.json` (MTMR button payload) and `cache/ai-current.json` (metadata for `scripts/ai-action.sh focus`). Long-pressing runs `scripts/ai-action.sh cycle`, writing `cache/agents/.cycle` to rotate between multiple simultaneous agents. Terminating an agent's macOS app automatically clears its state file.

---

## 7. Music Monitoring (`MusicMonitor`)

- Dynamically loads `/System/Library/PrivateFrameworks/MediaRemote.framework` via `CFBundleCreate` and registers for Now Playing push notifications (`kMRMediaRemoteNowPlayingInfoDidChangeNotification`, etc.).
- When `music.onlyYtmRs` is `false` (the default), any active media client reported by `MediaRemote` is shown. When `true`, only `io.github.grapedjuice.ytm-rs` is matched.
- Writes `cache/music-status.json` (title + artist truncated to `music.maxTitleLength`, with `music.note` or `pause.fill` SF Symbol) and `cache/music-current.json` (client bundle ID + display name for `--open-music-app`).
- Tap actions in `presets/05-music.json`:
  - **Single tap:** `hidKey` `16` (play/pause)
  - **Double tap:** `hidKey` `17` (next track)
  - **Long tap:** `mtmr-hub --open-music-app`
