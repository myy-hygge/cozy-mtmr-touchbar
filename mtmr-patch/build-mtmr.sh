#!/usr/bin/env bash
# Compiles official MTMR v0.29 + CozyPixelWorldBarItem into a staged .app bundle
# using Xcode Command Line Tools only (no Xcode.app required), reusing Resources
# and Sparkle.framework from a stock MTMR v0.29 app bundle.
#
# This script NEVER overwrites /Applications/MTMR.app directly; it always writes
# to --out-app (default: ./build/MTMR.app).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UPSTREAM_REPO="https://github.com/Toxblh/MTMR.git"
UPSTREAM_TAG="v0.29"
UPSTREAM_COMMIT="6c58d0bfc51bcdac2c47730136771822bc95c465"

PATCH_FILE="$SCRIPT_DIR/mtmr-v0.29-cozy-world.patch"
WIDGET_FILE="$SCRIPT_DIR/CozyPixelWorldBarItem.swift"

STOCK_APP="/Applications/MTMR.app"
UPSTREAM_SRC=""
OUT_APP="$PWD/build/MTMR.app"
ARCH="$(uname -m)"
MIN_MACOS="12.0"
FORCE_VERSION=0
DRY_RUN=0

usage() {
  cat <<'EOF'
Usage: build-mtmr.sh [options]

Options:
  --stock-app <PATH>     Path to stock MTMR v0.29 .app bundle (default: /Applications/MTMR.app)
  --upstream-src <PATH>  Optional existing local Toxblh/MTMR v0.29 git checkout (skips network clone)
  --out-app <PATH>       Output path for compiled MTMR.app bundle (default: ./build/MTMR.app)
  --arch <ARCH>          Target architecture: x86_64 or arm64 (default: host uname -m)
  --min-macos <VER>      Minimum macOS deployment target (default: 12.0)
  --force-version        Continue even if stock app CFBundleShortVersionString is not 0.29
  --dry-run              Validate inputs and print planned build steps without compiling
  -h, --help             Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --stock-app)
      STOCK_APP="$2"; shift 2 ;;
    --upstream-src)
      UPSTREAM_SRC="$2"; shift 2 ;;
    --out-app)
      OUT_APP="$2"; shift 2 ;;
    --arch)
      ARCH="$2"; shift 2 ;;
    --min-macos)
      MIN_MACOS="$2"; shift 2 ;;
    --force-version)
      FORCE_VERSION=1; shift ;;
    --dry-run)
      DRY_RUN=1; shift ;;
    -h|--help)
      usage; exit 0 ;;
    *)
      echo "ERROR: Unknown option: $1" >&2
      usage >&2
      exit 1 ;;
  esac
done

case "$ARCH" in
  x86_64|arm64) ;;
  *)
    echo "ERROR: Unsupported architecture '$ARCH' (expected x86_64 or arm64)." >&2
    exit 1 ;;
esac

TARGET="${ARCH}-apple-macos${MIN_MACOS}"

# Refuse direct overwrite of /Applications/MTMR.app from this low-level build script
RESOLVED_OUT="$(python3 -c 'import os,sys; print(os.path.realpath(os.path.abspath(sys.argv[1])))' "$OUT_APP")"
if [ "$RESOLVED_OUT" = "/Applications/MTMR.app" ]; then
  echo "ERROR: --out-app must be a staging path, not /Applications/MTMR.app." >&2
  exit 1
fi

for req in xcrun clang swiftc git ditto codesign plutil; do
  if ! command -v "$req" >/dev/null 2>&1; then
    echo "ERROR: Required tool '$req' not found. Install Xcode Command Line Tools: xcode-select --install" >&2
    exit 1
  fi
done

if [ ! -f "$PATCH_FILE" ] || [ ! -f "$WIDGET_FILE" ]; then
  echo "ERROR: Missing patch or widget source in $SCRIPT_DIR" >&2
  exit 1
fi

if [ ! -d "$STOCK_APP/Contents/Frameworks/Sparkle.framework" ]; then
  echo "ERROR: Valid stock MTMR.app not found at: $STOCK_APP" >&2
  echo "Install official MTMR v0.29 first: https://github.com/Toxblh/MTMR/releases/tag/v0.29" >&2
  exit 1
fi

STOCK_VER="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$STOCK_APP/Contents/Info.plist" 2>/dev/null || echo "unknown")"
if [ "$STOCK_VER" != "0.29" ] && [ "$FORCE_VERSION" -ne 1 ]; then
  echo "ERROR: Expected stock MTMR version 0.29, found '$STOCK_VER' at $STOCK_APP." >&2
  echo "Use --force-version only if you have verified compatibility." >&2
  exit 1
fi

SDK="$(xcrun --sdk macosx --show-sdk-path)"

echo "=== Cozy MTMR Build Configuration ==="
echo "  Target:       $TARGET"
echo "  macOS SDK:    $SDK"
echo "  Stock App:    $STOCK_APP (v$STOCK_VER)"
echo "  Output App:   $OUT_APP"
if [ -n "$UPSTREAM_SRC" ]; then
  echo "  Upstream Src: $UPSTREAM_SRC (local archive)"
else
  echo "  Upstream Src: $UPSTREAM_REPO ($UPSTREAM_TAG / $UPSTREAM_COMMIT)"
fi

if [ "$ARCH" = "arm64" ]; then
  echo "NOTE: arm64 compilation and runtime behavior are currently experimental/unverified."
fi

if [ "$DRY_RUN" -eq 1 ]; then
  echo "[dry-run] Pre-flight checks passed. Skipping clone, patch, compilation, and signing."
  exit 0
fi

WORK_DIR="$(mktemp -d /tmp/cozy-mtmr-build.XXXXXX)"
trap 'rm -rf "$WORK_DIR"' EXIT

SRC_ROOT="$WORK_DIR/mtmr-src"
OBJ_DIR="$WORK_DIR/obj"
mkdir -p "$SRC_ROOT" "$OBJ_DIR"

echo "=== 1. Preparing clean upstream MTMR $UPSTREAM_TAG source ==="
if [ -n "$UPSTREAM_SRC" ]; then
  if [ ! -d "$UPSTREAM_SRC/.git" ]; then
    echo "ERROR: --upstream-src is not a git repository: $UPSTREAM_SRC" >&2
    exit 1
  fi
  # Export exact upstream commit cleanly without reading any dirty local working-tree files
  git -C "$UPSTREAM_SRC" archive "$UPSTREAM_COMMIT" | tar -x -C "$SRC_ROOT"
else
  git clone --depth 1 --branch "$UPSTREAM_TAG" "$UPSTREAM_REPO" "$SRC_ROOT"
  ACTUAL_COMMIT="$(git -C "$SRC_ROOT" rev-parse HEAD)"
  if [ "$ACTUAL_COMMIT" != "$UPSTREAM_COMMIT" ]; then
    echo "ERROR: Upstream $UPSTREAM_TAG commit mismatch (expected $UPSTREAM_COMMIT, got $ACTUAL_COMMIT)." >&2
    exit 1
  fi
fi

echo "=== 2. Applying minimal Cozy Pixel World patch ==="
if [ ! -d "$SRC_ROOT/.git" ]; then
  git -C "$SRC_ROOT" init -q
fi
git -C "$SRC_ROOT" apply --check "$PATCH_FILE"
git -C "$SRC_ROOT" apply "$PATCH_FILE"
cp "$WIDGET_FILE" "$SRC_ROOT/MTMR/Widgets/CozyPixelWorldBarItem.swift"

SRC="$SRC_ROOT/MTMR"

echo "=== 3. Compiling C/ObjC bridge files ($TARGET) ==="
for src_file in \
  "$SRC/CBridge/AMR_ANSIEscapeHelper.m" \
  "$SRC/CBridge/LaunchAtLoginController.m" \
  "$SRC/CBridge/TouchBarSupport.m"; do
  out_obj="$OBJ_DIR/$(basename "$src_file").o"
  /usr/bin/clang -c "$src_file" \
    -target "$TARGET" \
    -isysroot "$SDK" \
    -fobjc-arc -fmodules -O2 \
    -I"$SRC/CBridge" \
    -o "$out_obj"
done

/usr/bin/clang -c "$SRC/CBridge/DeprecatedCarbonAPI.c" \
  -target "$TARGET" \
  -isysroot "$SDK" \
  -O2 \
  -I"$SRC/CBridge" \
  -o "$OBJ_DIR/DeprecatedCarbonAPI.c.o"

echo "=== 4. Compiling Swift sources (MTMR v0.29 + CozyPixelWorldBarItem) ==="
SWIFT_FILES=()
while IFS= read -r f; do
  SWIFT_FILES+=("$f")
done < <(find "$SRC" -name "*.swift" | sort)

echo "  Swift file count: ${#SWIFT_FILES[@]}"

/usr/bin/swiftc \
  -O \
  -target "$TARGET" \
  -sdk "$SDK" \
  -swift-version 5 \
  -module-name MTMR \
  -import-objc-header "$SRC/CBridge/TouchBarPrivateApi-Bridging.h" \
  -I "$SRC/CBridge" \
  -F "$SRC_ROOT" \
  -F "$STOCK_APP/Contents/Frameworks" \
  -F "$SDK/System/Library/PrivateFrameworks" \
  -F "/System/Library/PrivateFrameworks" \
  -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
  -framework Sparkle \
  -framework Cocoa \
  -framework AppKit \
  -framework Foundation \
  -framework CoreDisplay \
  -framework CoreBrightness \
  -framework DFRFoundation \
  -framework MultitouchSupport \
  -framework Carbon \
  -framework CoreAudio \
  -framework AVFoundation \
  -framework CoreLocation \
  -framework DiskArbitration \
  -framework EventKit \
  -framework IOKit \
  -framework QuartzCore \
  -framework ScriptingBridge \
  -framework ServiceManagement \
  -framework SwiftUI \
  -framework UserNotifications \
  -framework CryptoKit \
  -framework Combine \
  "$OBJ_DIR/"*.o \
  "${SWIFT_FILES[@]}" \
  -o "$WORK_DIR/MTMR"

echo "=== 5. Assembling and ad-hoc signing staged MTMR.app ==="
mkdir -p "$(dirname "$OUT_APP")"
rm -rf "$OUT_APP"
ditto "$STOCK_APP" "$OUT_APP"
cp "$WORK_DIR/MTMR" "$OUT_APP/Contents/MacOS/MTMR"
chmod +x "$OUT_APP/Contents/MacOS/MTMR"

codesign --force --deep --sign - "$OUT_APP"
codesign --verify --deep --strict "$OUT_APP"

echo "=== Build SUCCESS ==="
file "$OUT_APP/Contents/MacOS/MTMR"
ls -lh "$OUT_APP/Contents/MacOS/MTMR"
