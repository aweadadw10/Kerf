#!/usr/bin/env bash
#
# package-dmg.sh — Wrap dist/Kerf.app in a draggable DMG installer.
#
# Output: dist/Kerf-<version>.dmg
#
# Layout inside the mounted DMG:
#   Kerf.app                 ← the signed bundle from build-and-sign.sh
#   Applications  (symlink)  ← user drags Kerf onto this to install
#
# The DMG is unsigned (ad-hoc cert can't sign disk images). End users
# strip the `com.apple.quarantine` xattr with `xattr -cr` after the first
# launch — documented in README.
#
# Requires: hdiutil (built into macOS), and an existing dist/Kerf.app
# produced by ./scripts/build-and-sign.sh.

set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="Kerf"
DIST_DIR="dist"
APP_PATH="$DIST_DIR/$APP_NAME.app"

# Pull the version from Info.plist so the DMG name tracks releases.
if [[ ! -d "$APP_PATH" ]]; then
    echo "❌ $APP_PATH not found. Run ./scripts/build-and-sign.sh first."
    exit 1
fi
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP_PATH/Contents/Info.plist")"
DMG_NAME="$APP_NAME-$VERSION"
DMG_PATH="$DIST_DIR/$DMG_NAME.dmg"
STAGING="$DIST_DIR/.dmg-staging"

echo "▶ Staging DMG contents at $STAGING…"
rm -rf "$STAGING" "$DMG_PATH"
mkdir -p "$STAGING"
# `cp -R` (not -a) keeps the codesignature seal intact across hardlinks.
cp -R "$APP_PATH" "$STAGING/$APP_NAME.app"
ln -s /Applications "$STAGING/Applications"

# Build the DMG. UDZO = zlib-compressed read-only — smallest size for a
# fully-baked installer; `hdiutil convert` is unnecessary because we
# create it compressed in one shot.
echo "▶ Creating $DMG_PATH…"
hdiutil create \
    -volname "$APP_NAME $VERSION" \
    -srcfolder "$STAGING" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    "$DMG_PATH" >/dev/null

rm -rf "$STAGING"

# Strip the quarantine xattr on the producer side so the dev never hits
# Gatekeeper on a freshly-built DMG; consumers who download from GitHub
# Releases still need `xattr -cr /Applications/Kerf.app` after install.
xattr -cr "$DMG_PATH" 2>/dev/null || true

SIZE="$(du -h "$DMG_PATH" | cut -f1)"
echo ""
echo "✓ $DMG_PATH ($SIZE)"
echo "  Mount with: open '$DMG_PATH'"
echo "  Verify with: hdiutil verify '$DMG_PATH'"
