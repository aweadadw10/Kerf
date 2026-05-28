#!/usr/bin/env bash
#
# sign-dmg-for-sparkle.sh — Produce the Sparkle `<enclosure>` line for a
# release DMG. Run this after `package-dmg.sh` has produced
# `dist/Kerf-X.Y.Z.dmg`, then paste the printed XML into `appcast.xml`.
#
# Reads the EdDSA private key from the macOS Keychain item
# `SUSignatureService` (created once by
# `.build/artifacts/sparkle/Sparkle/bin/generate_keys`). Sparkle on the
# user's machine verifies the resulting `sparkle:edSignature` attribute
# against the `SUPublicEDKey` baked into Info.plist.

set -euo pipefail

cd "$(dirname "$0")/.."

DMG_PATH="${1:-}"
if [[ -z "$DMG_PATH" ]]; then
    # Default: pick up the only DMG in dist/.
    DMG_PATH="$(ls dist/Kerf-*.dmg 2>/dev/null | head -1 || true)"
fi
if [[ -z "$DMG_PATH" || ! -f "$DMG_PATH" ]]; then
    echo "Usage: $0 [path/to/Kerf-X.Y.Z.dmg]"
    echo "       or place a single DMG in dist/ and run with no arguments."
    exit 1
fi

SIGN_TOOL="$(find .build/artifacts/sparkle -name sign_update -type f 2>/dev/null | head -1 || true)"
if [[ -z "$SIGN_TOOL" ]]; then
    echo "❌ sign_update not found. Run \`swift build\` first to fetch the Sparkle artifact."
    exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' dist/Kerf.app/Contents/Info.plist)"
LENGTH="$(stat -f%z "$DMG_PATH")"
PUBDATE="$(date -u +"%a, %d %b %Y %H:%M:%S +0000")"

echo "▶ Signing $DMG_PATH with EdDSA private key from Keychain…"
SIGN_OUTPUT="$("$SIGN_TOOL" "$DMG_PATH")"
# sign_update prints e.g.  sparkle:edSignature="..." length="..."
ED_SIG="$(echo "$SIGN_OUTPUT" | sed -nE 's/.*sparkle:edSignature="([^"]+)".*/\1/p')"

if [[ -z "$ED_SIG" ]]; then
    echo "❌ Could not extract sparkle:edSignature from sign_update output:"
    echo "$SIGN_OUTPUT"
    exit 1
fi

# Read the GitHub repo from `origin` so the URL template tracks the
# user's actual fork without manual edits. If origin isn't a GitHub
# URL we leave a placeholder for them to fix up.
REPO_URL="$(git config --get remote.origin.url 2>/dev/null || true)"
if [[ "$REPO_URL" =~ github.com[/:]([^/]+/[^/.]+) ]]; then
    GH_PATH="${BASH_REMATCH[1]}"
    ENCLOSURE_URL="https://github.com/$GH_PATH/releases/download/v$VERSION/$(basename "$DMG_PATH")"
else
    ENCLOSURE_URL="https://example.com/kerf/$(basename "$DMG_PATH")"
fi

cat <<EOF

────────────────────────────────────────────────────────────
Paste this <item> into appcast.xml (replace the previous one):
────────────────────────────────────────────────────────────

<item>
    <title>Version $VERSION</title>
    <pubDate>$PUBDATE</pubDate>
    <sparkle:version>1</sparkle:version>
    <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
    <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
    <description><![CDATA[
        <!-- TODO: paste release notes (markdown or html) here -->
    ]]></description>
    <enclosure
        url="$ENCLOSURE_URL"
        length="$LENGTH"
        type="application/octet-stream"
        sparkle:edSignature="$ED_SIG" />
</item>

EOF
