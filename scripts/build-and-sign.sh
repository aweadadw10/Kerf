#!/usr/bin/env bash
#
# build-and-sign.sh — Build Kerf as a proper macOS .app bundle and ad-hoc
# sign it so it can be double-clicked from Finder.
#
# Output: dist/Kerf.app
#
# Resource bundle layout: SwiftPM-generated `.bundle` directories go into
# `Contents/Resources/` (the canonical macOS location). Runtime lookup is
# routed through `KerfResources` (Sources/KerfUI/Bundling/) which probes
# `Bundle.main.url(forResource: "Kerf_KerfUI", withExtension: "bundle")`
# first, falling back to SwiftPM's auto-generated `Bundle.module` for
# `swift run` dev mode.

set -euo pipefail

cd "$(dirname "$0")/.."

CONFIG="${CONFIG:-release}"
APP_NAME="Kerf"
BUNDLE_ID="com.kerf.app"
DIST_DIR="dist"
APP_DIR="$DIST_DIR/$APP_NAME.app"
CONTENTS="$APP_DIR/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"

# Build a universal (arm64 + x86_64) binary. Single-arch arm64 builds
# silently fail to launch on Intel Macs — launchd rejects an
# architecture-mismatched binary without any user-visible error, which
# was exactly the bug a v0.1.0 alpha tester hit: ran `xattr -cr ...`,
# opened Kerf, nothing happened. The Sparkle.framework SwiftPM
# distributes is already universal, so this just brings the main binary
# into line. `--arch arm64 --arch x86_64` produces the universal binary
# under .build/apple/Products/Release/ (different layout from the
# per-arch debug/release directories).
ARCHES=( "--arch" "arm64" "--arch" "x86_64" )
BUILD_DIR="$(swift build -c "$CONFIG" "${ARCHES[@]}" --show-bin-path)"

echo "▶ Building $APP_NAME ($CONFIG, universal arm64 + x86_64)…"
swift build -c "$CONFIG" "${ARCHES[@]}"

echo "▶ Wiping previous bundle at $APP_DIR…"
rm -rf "$APP_DIR"
mkdir -p "$MACOS" "$RESOURCES"

echo "▶ Copying executable…"
cp "$BUILD_DIR/$APP_NAME" "$MACOS/$APP_NAME"
chmod +x "$MACOS/$APP_NAME"

echo "▶ Copying Info.plist + AppIcon…"
cp Resources/Info.plist "$CONTENTS/Info.plist"
cp Resources/AppIcon.icns "$RESOURCES/AppIcon.icns"

# Copy every SwiftPM-generated resource bundle into `Contents/Resources/`.
# `KerfResources.bundle` looks them up there at runtime.
echo "▶ Copying SwiftPM resource bundles…"
shopt -s nullglob
for bundle in "$BUILD_DIR"/*.bundle; do
    bundle_name="$(basename "$bundle")"
    cp -R "$bundle" "$RESOURCES/$bundle_name"
done
shopt -u nullglob

# Embed Sparkle.framework into Contents/Frameworks/. Sparkle 2.x ships
# as a binary xcframework via SwiftPM. Layout differs between the two
# build paths we use:
#   - single-arch build: .build/<arch>/<config>/Sparkle.framework
#   - universal build:   .build/apple/Products/Release/Frameworks/Sparkle.framework
# Prefer the Frameworks/ subdir first (universal layout) and fall back
# to the flat layout for single-arch dev builds. Sparkle's
# Contents/XPCServices/ + Updater.app are bundled inside the framework
# either way, so this single copy gives us the whole helper chain.
SPARKLE_SRC=""
if [[ -d "$BUILD_DIR/Frameworks/Sparkle.framework" ]]; then
    SPARKLE_SRC="$BUILD_DIR/Frameworks/Sparkle.framework"
elif [[ -d "$BUILD_DIR/Sparkle.framework" ]]; then
    SPARKLE_SRC="$BUILD_DIR/Sparkle.framework"
fi
if [[ -d "$SPARKLE_SRC" ]]; then
    echo "▶ Embedding Sparkle.framework…"
    mkdir -p "$CONTENTS/Frameworks"
    cp -R "$SPARKLE_SRC" "$CONTENTS/Frameworks/Sparkle.framework"

    # SwiftPM bakes only `@executable_path/` into LC_RPATH; for an .app
    # bundle we also need `@executable_path/../Frameworks`. Without this
    # dyld looks for Sparkle inside Contents/MacOS/ and the binary
    # crashes at launch ("Library not loaded: @rpath/Sparkle.framework…").
    if ! otool -l "$MACOS/$APP_NAME" | grep -q "@executable_path/../Frameworks"; then
        install_name_tool -add_rpath "@executable_path/../Frameworks" "$MACOS/$APP_NAME"
    fi
else
    echo "⚠️  Sparkle.framework not found at $SPARKLE_SRC — skipping. Auto-update will be disabled."
fi

# Ad-hoc sign. We sign nested artifacts first (deepest → shallowest) so
# every component carries a valid seal before the outer .app gets sealed.
# `--options runtime` opts into hardened runtime; the `-` identity is
# ad-hoc, which is acceptable for GitHub-Releases distribution.
echo "▶ Ad-hoc signing nested components…"
if [[ -d "$CONTENTS/Frameworks/Sparkle.framework" ]]; then
    # Sign every Mach-O helper Sparkle ships, then the framework itself.
    find "$CONTENTS/Frameworks/Sparkle.framework" \
        \( -name "Autoupdate" -o -name "Updater.app" -o -name "*.xpc" \) \
        -print 2>/dev/null \
        | while read -r helper; do
            codesign --force --options runtime --sign - "$helper" 2>/dev/null || true
        done
    codesign --force --options runtime --sign - "$CONTENTS/Frameworks/Sparkle.framework"
fi

echo "▶ Ad-hoc signing app bundle…"
# The entitlements disable library validation so dyld will load
# Sparkle.framework even though Kerf and Sparkle have different
# ad-hoc identities. See Resources/Kerf.entitlements for the rationale.
codesign --force --deep --options runtime \
    --entitlements Resources/Kerf.entitlements \
    --sign - "$APP_DIR"
codesign --verify --deep --strict --verbose=2 "$APP_DIR"

# Strip the quarantine xattr so the app launches cleanly from the build
# machine. End users still need `xattr -cr` after downloading the DMG —
# documented in the README. (Locked .strings files inside dependency
# bundles raise harmless permission errors; mute stderr.)
xattr -cr "$APP_DIR" 2>/dev/null || true

SIZE=$(du -sh "$APP_DIR" | cut -f1)
echo ""
echo "✓ $APP_DIR ($SIZE)"
echo "  Bundle ID: $BUNDLE_ID"
echo "  Open with: open $APP_DIR"
