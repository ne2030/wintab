#!/bin/bash
set -euo pipefail

# WindowLens Build Script
# Creates a .app bundle and optionally a .dmg for distribution

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
BUILD_DIR="$PROJECT_DIR/.build"
APP_NAME="WinTab"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
DMG_NAME="$APP_NAME.dmg"
DMG_PATH="$BUILD_DIR/$DMG_NAME"
VERSION=$(grep -o 'CFBundleShortVersionString</key>[^<]*<string>[^<]*' "$PROJECT_DIR/Resources/Info.plist" | grep -o '[0-9.]*$' || echo "1.0.0")

echo "=== Building $APP_NAME v$VERSION ==="

# Step 1: Build release binary
echo "[1/4] Building release binary..."
cd "$PROJECT_DIR"
swift build -c release 2>&1 | tail -3

BINARY="$BUILD_DIR/release/$APP_NAME"
if [ ! -f "$BINARY" ]; then
    echo "ERROR: Binary not found at $BINARY"
    exit 1
fi
echo "  Binary: $(du -h "$BINARY" | cut -f1) at $BINARY"

# Step 2: Create .app bundle
echo "[2/4] Creating .app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

# Copy binary
cp "$BINARY" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

# Copy Info.plist
cp "$PROJECT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/"

# Copy entitlements (for reference, not embedded without codesign)
cp "$PROJECT_DIR/Resources/WindowLens.entitlements" "$APP_BUNDLE/Contents/Resources/"

# Create PkgInfo
echo -n "APPL????" > "$APP_BUNDLE/Contents/PkgInfo"

# Copy app icon if exists
if [ -f "$PROJECT_DIR/Resources/AppIcon.icns" ]; then
    cp "$PROJECT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/"
fi

echo "  App bundle: $APP_BUNDLE"

# Step 3: Code sign (ad-hoc for development, stable for end users who don't rebuild)
echo "[3/5] Code signing (ad-hoc)..."
codesign --force --deep --sign - "$APP_BUNDLE" 2>&1 || echo "  Warning: codesign failed (may need Xcode CLI tools)"
# Reset Accessibility TCC entry so the new signature gets a fresh prompt on next launch
tccutil reset Accessibility com.wintab.app 2>/dev/null || true

# Step 4: Register with Launch Services (required for MenuBarExtra to work)
echo "[4/5] Registering with Launch Services..."
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP_BUNDLE" 2>&1 || true

# Step 5: Create DMG
echo "[5/5] Creating DMG..."
rm -f "$DMG_PATH"

# Create temporary directory for DMG contents
DMG_TEMP="$BUILD_DIR/dmg-temp"
rm -rf "$DMG_TEMP"
mkdir -p "$DMG_TEMP"

# Copy app to temp directory
cp -R "$APP_BUNDLE" "$DMG_TEMP/"

# Create symlink to /Applications
ln -s /Applications "$DMG_TEMP/Applications"

# Create DMG
hdiutil create -volname "$APP_NAME" \
    -srcfolder "$DMG_TEMP" \
    -ov -format UDZO \
    "$DMG_PATH" 2>&1 | grep -v "^$"

# Cleanup
rm -rf "$DMG_TEMP"

echo ""
echo "=== Build Complete ==="
echo "  App: $APP_BUNDLE"
echo "  DMG: $DMG_PATH ($(du -h "$DMG_PATH" | cut -f1))"
echo ""
echo "To install: Open $DMG_NAME and drag WinTab to Applications"
echo "First run: Right-click → Open (bypasses Gatekeeper for unsigned apps)"
