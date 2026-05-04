#!/bin/bash
# build.sh — Build Il Grillo from terminal (no Xcode required)
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR=".build/release"
APP_BUNDLE="$SCRIPT_DIR/Il Grillo.app"

echo "🦗 Building Il Grillo..."
swift build -c release 2>&1

if [ ! -f "$BUILD_DIR/IlGrillo" ]; then
    echo "❌ Build failed."
    exit 1
fi

# Generate cricket icon
echo "🎨 Generating icon..."
swift "$SCRIPT_DIR/Scripts/make_icon.swift" /tmp

# Assemble .app bundle
echo "📦 Assembling app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BUILD_DIR/IlGrillo"         "$APP_BUNDLE/Contents/MacOS/IlGrillo"
cp "$SCRIPT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/"
cp /tmp/AppIcon.icns              "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
echo -n "APPL????" >              "$APP_BUNDLE/Contents/PkgInfo"

# Point Info.plist at the icon
/usr/libexec/PlistBuddy -c "Set :CFBundleIconFile AppIcon" "$APP_BUNDLE/Contents/Info.plist" 2>/dev/null || \
/usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP_BUNDLE/Contents/Info.plist"

echo ""
echo "✅ Build complete!"
echo "   App bundle: $APP_BUNDLE"
echo ""
echo "   To run:    open \"$APP_BUNDLE\""
echo "   To install: cp -r \"$APP_BUNDLE\" /Applications/"
