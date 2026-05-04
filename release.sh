#!/bin/bash
# release.sh — Build, code-sign, notarize, and package Il Grillo for distribution
#
# Prerequisites:
#   1. Apple Developer account ($99/year)
#   2. Developer ID Application certificate installed in Keychain
#   3. App-specific password stored in Keychain for notarytool
#
# Setup (one-time):
#   xcrun notarytool store-credentials "IlGrillo-Notary" \
#       --apple-id "your@email.com" \
#       --team-id "YOUR_TEAM_ID" \
#       --password "app-specific-password"
#
# Usage:
#   ./release.sh
#
set -e

APP_NAME="Il Grillo"
BUNDLE_ID="com.ilgrillo.app"
BINARY_NAME="IlGrillo"
VERSION=$(grep -A1 "CFBundleShortVersionString" Resources/Info.plist | tail -1 | sed 's/[^0-9.]//g')
DMG_NAME="IlGrillo-${VERSION}.dmg"

# ── Configurable ─────────────────────────────────────────────
# Set these to your actual values:
SIGNING_IDENTITY="${SIGNING_IDENTITY:-Developer ID Application: Your Name (TEAM_ID)}"
NOTARY_PROFILE="${NOTARY_PROFILE:-IlGrillo-Notary}"
# ─────────────────────────────────────────────────────────────

echo "🦗 Building Il Grillo v${VERSION} for release..."

# 1. Build release binary
swift build -c release 2>&1

BINARY=".build/release/${BINARY_NAME}"
if [ ! -f "$BINARY" ]; then
    echo "❌ Build failed — binary not found."
    exit 1
fi

# 2. Create .app bundle
APP_DIR="release/${APP_NAME}.app"
rm -rf release
mkdir -p "${APP_DIR}/Contents/MacOS"
mkdir -p "${APP_DIR}/Contents/Resources"

cp "$BINARY" "${APP_DIR}/Contents/MacOS/${BINARY_NAME}"
cp Resources/Info.plist "${APP_DIR}/Contents/"

# Create minimal PkgInfo
echo -n "APPL????" > "${APP_DIR}/Contents/PkgInfo"

echo "✅ App bundle created at ${APP_DIR}"

# 3. Code sign
echo "🔐 Code signing..."
codesign --force --deep --options runtime \
    --sign "${SIGNING_IDENTITY}" \
    --entitlements /dev/null \
    "${APP_DIR}"
echo "✅ Code signed."

# 4. Create DMG
echo "📦 Creating DMG..."
hdiutil create -volname "${APP_NAME}" \
    -srcfolder "release" \
    -ov -format UDZO \
    "release/${DMG_NAME}"
echo "✅ DMG created: release/${DMG_NAME}"

# 5. Notarize
echo "🍎 Submitting for notarization..."
xcrun notarytool submit "release/${DMG_NAME}" \
    --keychain-profile "${NOTARY_PROFILE}" \
    --wait

# 6. Staple
echo "📎 Stapling notarization ticket..."
xcrun stapler staple "release/${DMG_NAME}"

echo ""
echo "🎉 Done! Distributable DMG: release/${DMG_NAME}"
echo "   Users can download this, open the DMG, and drag to /Applications."
