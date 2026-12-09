# Troubleshooting & Known Limitations

This document records verified behaviors, known architectural constraints, and unverified platform risks. It avoids claiming fixes for environments that have not yet been tested.

---

## 1. Shortcuts or Media Keys Do Not Fire (Accessibility Permission)

- **Symptom:** Contextual `keyCombo` shortcuts (`presets/03-shortcuts.json`) or media `hidKey` taps (`presets/05-music.json`) do not register.
- **Cause:** macOS requires **Accessibility** permission for MTMR to post synthetic keyboard and media events.
- **Check:** Open **System Settings → Privacy & Security → Accessibility** and confirm **MTMR** is enabled.

---

## 2. Accessibility Permission Resets After Building Patched `MTMR.app`

- **Symptom:** MTMR appears checked in Accessibility settings, yet shortcuts stop working right after installing a locally compiled patched `MTMR.app`.
- **Cause:** Local compilation uses ad-hoc code signing (`codesign --force --deep --sign -`), which changes the app bundle's code directory hash (CDHash). macOS TCC treats the rebuilt binary as a different identity even though the bundle identifier (`Toxblh.MTMR`) is unchanged.
- **Resolution:** Remove **MTMR** from **System Settings → Privacy & Security → Accessibility** using the `–` button, re-add `/Applications/MTMR.app`, and restart MTMR.

---

## 3. MTMR Version Compatibility & Sparkle Auto-Updates

- **Exact Version Target:** `mtmr-patch/mtmr-v0.29-cozy-world.patch` targets upstream `Toxblh/MTMR` tag **`v0.29`** (commit `6c58d0bfc51bcdac2c47730136771822bc95c465`). Applying it to a different MTMR version may fail or require rebasing.
- **Sparkle Overwrite Risk:** Stock MTMR bundles Sparkle for automatic updates (`SUEnableAutomaticChecks`). Accepting a Sparkle update on a locally patched `MTMR.app` will overwrite `/Applications/MTMR.app` with an unpatched upstream release, causing `"type": "cozyPixelWorld"` to stop rendering. Future installation must disable Sparkle automatic update checks on the patched build (and re-enable them on rollback to stock MTMR).

---

## 4. Private `MediaRemote.framework` Uncertainty on Newer macOS Versions

- **Context:** `hub/mtmr-hub.swift` loads `/System/Library/PrivateFrameworks/MediaRemote.framework` dynamically via `CFBundle` to receive Now Playing push notifications without polling AppleScript.
- **Risk Status:** Verified on macOS 14.8.9 (`x86_64`). Newer macOS releases (such as macOS 15.4+) have introduced stricter entitlement/access restrictions around private `MediaRemote` APIs for third-party binaries.
- **Current Guidance:** Because macOS 15+ has not yet been tested with this codebase, Now Playing behavior on macOS 15+ should be treated as **unverified**. If `MediaRemote` returns empty client metadata on a newer macOS release, the Now Playing pill will remain cleanly hidden while all other Touch Bar modules continue functioning.

---

## 5. Missing Optional Applications

- **AI Tools (Antigravity, OpenCode, Codex CLI):** All AI hooks are opt-in and disabled by default. Missing AI apps cause zero errors.
- **Media Players (`ytm-rs`, Spotify, Apple Music):** Contextual `matchAppId` entries in `presets/03-shortcuts.json` only activate when a matching app is frontmost; uninstalled apps are harmlessly ignored. If `music.longTapBundleId` points to an app that is not installed, `mtmr-hub --open-music-app` exits cleanly without error.

---

## 6. Touch Bar Width Differences Across MacBook Pro Models

- **Context:** `cozy-world/world.json` currently sets `"width": 720`.
- **Risk:** Usable center Touch Bar width varies depending on MacBook Pro generation (13" vs 15"/16", physical vs virtual Escape key, Control Strip configuration).
- **Mitigation:** If Cozy Pixel World clips or crowds the right-hand system controls, adjust `width` (and `cat.maxX`) in `world.json`. Note that non-`720` widths have not yet been visually verified across all Touch Bar models.

---

## 7. Apple Silicon (`arm64`) Status

- The packaged source code avoids hardcoded `x86_64` assumptions, and future builds are intended to target the host architecture (`$(uname -m)`).
- However, compilation and runtime execution of both `mtmr-hub` and patched MTMR `v0.29` have **not yet been verified** on Apple Silicon (`arm64`) Touch Bar MacBook Pros (13" M1/M2). Do not assume `arm64` or universal binary compatibility until tested on real hardware.
