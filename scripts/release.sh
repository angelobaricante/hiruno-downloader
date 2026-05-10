#!/usr/bin/env bash
# Builds a notarized, stapled Release .dmg of HirunoDownloader.
#
# Prereqs (one-time):
#   - Developer ID Application certificate in login keychain
#   - bash scripts/setup-notarization.sh   (stores notarytool creds)
#
# Output: build/HirunoDownloader-<version>.dmg  (notarized + stapled, ready to share)
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

# --------------------------------------------------------------------------
# Config
# --------------------------------------------------------------------------
SCHEME="HirunoDownloader"
PROJECT_FILE="HirunoDownloader.xcodeproj"
PRODUCT_NAME="HirunoDownloader"
TEAM_ID="VV9H6X2WST"
SIGNING_IDENTITY="Developer ID Application: Mark Angelo Baricante (${TEAM_ID})"
NOTARY_PROFILE="HirunoNotarization"

BUILD_DIR="$PROJECT_ROOT/build"
ARCHIVE_PATH="$BUILD_DIR/${PRODUCT_NAME}.xcarchive"
EXPORT_DIR="$BUILD_DIR/export"
DMG_VOL_NAME="Hiruno Downloader"

ENT_APP="signing/HirunoDownloader.entitlements"
ENT_YTDLP="signing/yt-dlp.entitlements"
ENT_FFMPEG="signing/ffmpeg.entitlements"

# --------------------------------------------------------------------------
# Sanity checks
# --------------------------------------------------------------------------
echo "==> Pre-flight checks"
security find-identity -v -p codesigning | grep -q "$SIGNING_IDENTITY" || {
    echo "ERROR: Developer ID identity not found:"
    echo "  $SIGNING_IDENTITY"
    echo "Run 'security find-identity -v -p codesigning' to see what's available."
    exit 1
}
xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 || {
    echo "ERROR: notarytool keychain profile '$NOTARY_PROFILE' missing or invalid."
    echo "Run: bash scripts/setup-notarization.sh"
    exit 1
}
[[ -f "HirunoDownloader/Resources/yt-dlp_macos" && -f "HirunoDownloader/Resources/ffmpeg" ]] || {
    echo "ERROR: bundled binaries missing. Run: bash scripts/fetch-binaries.sh"
    exit 1
}
command -v hdiutil >/dev/null || { echo "hdiutil missing"; exit 1; }
echo "  Identity OK, notarytool OK, binaries present."

# --------------------------------------------------------------------------
# Pull version from Info.plist
# --------------------------------------------------------------------------
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" \
    "HirunoDownloader/Info.plist")
echo "==> Building ${PRODUCT_NAME} ${VERSION}"

# --------------------------------------------------------------------------
# Clean build dir
# --------------------------------------------------------------------------
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

# --------------------------------------------------------------------------
# Archive (Release config; xcodegen project.yml sets hardened runtime + Developer ID)
# --------------------------------------------------------------------------
echo "==> xcodebuild archive"
xcodebuild \
    -project "$PROJECT_FILE" \
    -scheme "$SCHEME" \
    -configuration Release \
    -archivePath "$ARCHIVE_PATH" \
    -destination 'generic/platform=macOS' \
    archive \
    | xcbeautify --quiet 2>/dev/null || xcodebuild \
        -project "$PROJECT_FILE" \
        -scheme "$SCHEME" \
        -configuration Release \
        -archivePath "$ARCHIVE_PATH" \
        -destination 'generic/platform=macOS' \
        archive

APP_IN_ARCHIVE="$ARCHIVE_PATH/Products/Applications/${PRODUCT_NAME}.app"
[[ -d "$APP_IN_ARCHIVE" ]] || { echo "Archive missing app"; exit 1; }

# --------------------------------------------------------------------------
# Re-sign bundled child executables (inside-out signing).
# xcodebuild signs the .app outer wrapper, but it doesn't apply the special
# entitlements that yt-dlp_macos (PyInstaller-frozen) needs under hardened
# runtime. We re-sign the children with their own entitlements, then re-sign
# the outer .app so its seal is consistent.
# --------------------------------------------------------------------------
APP="$EXPORT_DIR/${PRODUCT_NAME}.app"
mkdir -p "$EXPORT_DIR"
cp -R "$APP_IN_ARCHIVE" "$APP"

YTDLP="$APP/Contents/Resources/yt-dlp_macos"
FFMPEG="$APP/Contents/Resources/ffmpeg"

echo "==> Signing bundled binaries"
codesign --force --options=runtime --timestamp \
    --entitlements "$ENT_YTDLP" \
    --sign "$SIGNING_IDENTITY" \
    "$YTDLP"

codesign --force --options=runtime --timestamp \
    --entitlements "$ENT_FFMPEG" \
    --sign "$SIGNING_IDENTITY" \
    "$FFMPEG"

echo "==> Re-signing the .app"
codesign --force --options=runtime --timestamp \
    --entitlements "$ENT_APP" \
    --sign "$SIGNING_IDENTITY" \
    "$APP"

echo "==> Verifying signatures"
codesign --verify --deep --strict --verbose=2 "$APP"
codesign --display --verbose=2 "$YTDLP" 2>&1 | grep -E "Identifier|Authority|Runtime" | head -5
codesign --display --verbose=2 "$FFMPEG" 2>&1 | grep -E "Identifier|Authority|Runtime" | head -5

# --------------------------------------------------------------------------
# Build a DMG.
# We use hdiutil directly so there's no extra dependency on `create-dmg`.
# Layout: just the .app and an /Applications symlink, drag-to-install style.
# --------------------------------------------------------------------------
echo "==> Building DMG"
DMG_STAGING="$BUILD_DIR/dmg-staging"
DMG_PATH="$BUILD_DIR/${PRODUCT_NAME}-${VERSION}.dmg"
rm -rf "$DMG_STAGING"
mkdir -p "$DMG_STAGING"
cp -R "$APP" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"

hdiutil create \
    -volname "$DMG_VOL_NAME" \
    -srcfolder "$DMG_STAGING" \
    -ov \
    -format UDZO \
    "$DMG_PATH" >/dev/null

echo "  $DMG_PATH"

# --------------------------------------------------------------------------
# Notarize the DMG (Apple notarizes both the DMG and the app inside it).
# --------------------------------------------------------------------------
echo "==> Submitting to Apple notary service (this takes 1-5 minutes)"
xcrun notarytool submit "$DMG_PATH" \
    --keychain-profile "$NOTARY_PROFILE" \
    --wait

# --------------------------------------------------------------------------
# Staple the notarization ticket so Gatekeeper works offline.
# --------------------------------------------------------------------------
echo "==> Stapling notarization ticket"
xcrun stapler staple "$DMG_PATH"
xcrun stapler validate "$DMG_PATH"

# --------------------------------------------------------------------------
# Final Gatekeeper assessment
# --------------------------------------------------------------------------
echo "==> Gatekeeper check"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG_PATH" || true
spctl --assess --type execute --verbose=2 "$APP" || true

echo
echo "Release ready:"
echo "  $DMG_PATH"
echo
echo "Test it: double-click the DMG, drag the app to Applications, double-click."
echo "First-launch should NOT show 'unidentified developer' or 'cannot be opened'."
