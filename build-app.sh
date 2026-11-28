#!/bin/bash
# Builds Pomodoro Pet into a real Mac app, installs it, and launches it.
#
#   bash build-app.sh                  build + install + launch
#   bash build-app.sh --login-item     ...and also start it automatically at login
#
# Re-run it any time you change code or swap images in Assets/.
set -e
cd "$(dirname "$0")"

APP_NAME="Pomodoro Pet"
BIN_NAME="PomodoroPet"
BUNDLE_ID="com.local.pomodoropet"
INSTALL_DIR="$HOME/Applications"
APP_DIR="build/$APP_NAME.app"
ICON_KEY=""

echo "▸ Building (first time takes a minute)…"
swift build -c release

echo "▸ Assembling $APP_NAME.app…"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp ".build/release/$BIN_NAME" "$APP_DIR/Contents/MacOS/$BIN_NAME"

# Your artwork (pet.png, lock-background.jpg, ...) goes inside the app.
if [ -d Assets ]; then
  for f in Assets/*; do
    name=$(basename "$f")
    if [ -f "$f" ] && [ "$name" != "app-icon.png" ]; then
      cp "$f" "$APP_DIR/Contents/Resources/$name"
    fi
  done
fi

# Turn Assets/app-icon.png into a proper .icns (skipped quietly if anything goes wrong).
make_icon() {
  [ -f Assets/app-icon.png ] || return 1
  local iconset="build/AppIcon.iconset"
  rm -rf "$iconset"
  mkdir -p "$iconset"
  for size in 16 32 128 256 512; do
    sips -z $size $size Assets/app-icon.png --out "$iconset/icon_${size}x${size}.png" >/dev/null
    sips -z $((size*2)) $((size*2)) Assets/app-icon.png --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$iconset" -o "$APP_DIR/Contents/Resources/AppIcon.icns"
  rm -rf "$iconset"
  ICON_KEY="<key>CFBundleIconFile</key><string>AppIcon</string>"
}
make_icon || echo "  (no app icon this time — that's fine)"

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>$BIN_NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    $ICON_KEY
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

xattr -cr "$APP_DIR" 2>/dev/null || true
codesign --force --deep --sign - "$APP_DIR" 2>/dev/null || true

echo "▸ Installing to $INSTALL_DIR…"
mkdir -p "$INSTALL_DIR"
pkill -x "$BIN_NAME" 2>/dev/null || true   # quit any running copy first
sleep 0.5
rm -rf "$INSTALL_DIR/$APP_NAME.app"
cp -R "$APP_DIR" "$INSTALL_DIR/"

if [ "$1" = "--login-item" ]; then
  echo "▸ Adding to Login Items (macOS may ask permission to control System Events)…"
  osascript <<OSA || echo "  Couldn't add it automatically — add it by hand in System Settings → General → Login Items."
tell application "System Events"
  try
    delete login item "$APP_NAME"
  end try
  make login item at end with properties {path:"$INSTALL_DIR/$APP_NAME.app", hidden:true}
end tell
OSA
fi

echo "▸ Launching…"
open "$INSTALL_DIR/$APP_NAME.app"

echo
echo "Done. Look for the paw print in your menu bar."
echo "App lives at: $INSTALL_DIR/$APP_NAME.app"
