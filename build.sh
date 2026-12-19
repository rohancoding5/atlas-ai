#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Atlas AI"
EXEC="AtlasAI"
DIST="dist"
APP="$DIST/$APP_NAME.app"
BUILD="build"

rm -rf "$APP" "$BUILD"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$BUILD"

echo "Building the interface..."
(cd web && { [ -d node_modules ] || npm install --silent; } && npx vite build --logLevel error)
[ -f Resources/web/index.html ] || { echo "Web build failed"; exit 1; }

echo "Compiling..."
swiftc Sources/AtlasAI/*.swift -O -o "$APP/Contents/MacOS/$EXEC" -target arm64-apple-macosx14.0 2>&1 | grep -E "error" -A4 || true
[ -x "$APP/Contents/MacOS/$EXEC" ] || { echo "Build failed"; exit 1; }

cp Info.plist "$APP/Contents/Info.plist"
cp Resources/earth.jpg Resources/kokoro_server.py Resources/openclaw-setup.sh "$APP/Contents/Resources/"
cp "Resources/profiles/${RUN_TIER:-8}.json" "$APP/Contents/Resources/profile.json"
cp -R Resources/web "$APP/Contents/Resources/web"
cp Resources/brand/StatusIcon.png Resources/brand/StatusIcon@2x.png "$APP/Contents/Resources/"

echo "Making the icon..."
ICONSET="$BUILD/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
    sips -z $s $s Resources/brand/AppIcon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) Resources/brand/AppIcon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "Signing (ad hoc)..."
codesign --force --deep -s - "$APP"

if [ "${1:-}" = "--run" ]; then
    open "$APP"
    exit 0
fi

echo "Making the DMGs..."
for TIER in ${TIERS:-8 16 32 64}; do
    STAGE="$BUILD/dmg-$TIER"
    mkdir -p "$STAGE"
    cp -R "$APP" "$STAGE/"
    cp "Resources/profiles/$TIER.json" "$STAGE/$APP_NAME.app/Contents/Resources/profile.json"
    codesign --force --deep -s - "$STAGE/$APP_NAME.app" 2>/dev/null
    ln -s /Applications "$STAGE/Applications"
    DMG="$DIST/Atlas-AI-2.0-${TIER}GB.dmg"
    rm -f "$DMG"
    hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
    echo "  $DMG ($(du -h "$DMG" | cut -f1))"
done
rm -rf "$BUILD"
echo "Done."
