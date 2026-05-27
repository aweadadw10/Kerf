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

# Resolve the swift build output directory for the current arch.
BUILD_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

echo "▶ Building $APP_NAME ($CONFIG)…"
swift build -c "$CONFIG"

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

# Ad-hoc sign. `--deep` walks every nested bundle (resource bundles + Sparkle
# helpers in the future). `--options runtime` opts into hardened runtime so
# Gatekeeper warnings don't block local launch. The `-` identity means
# ad-hoc, which is acceptable for GitHub-Releases distribution.
echo "▶ Ad-hoc signing…"
codesign --force --deep --options runtime --sign - "$APP_DIR"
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
