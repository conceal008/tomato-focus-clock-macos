#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="番茄时光钟"
BUNDLE_DIR="${APP_NAME}.app"
BUNDLE_IDENTIFIER="io.github.conceal008.tomato-time-clock"
LEGACY_BUNDLE_DIRS=("PomodoroClock.app" "番茄光钟.app")
ICON_SRC="Resources/AppIcon.svg"
ICONSET="$BUNDLE_DIR/Contents/Resources/AppIcon.iconset"
ICON_PNG="/tmp/pomodoro-app-icon-1024.png"
BUILD_NUMBER="$(date +%Y%m%d%H%M)"

swift build -c release --product PomodoroClock
rm -rf "${LEGACY_BUNDLE_DIRS[@]}"
mkdir -p "$BUNDLE_DIR/Contents/MacOS" "$BUNDLE_DIR/Contents/Resources"
rm -rf "$BUNDLE_DIR/Contents/_CodeSignature" "$ICONSET"
cp ".build/release/PomodoroClock" "$BUNDLE_DIR/Contents/MacOS/PomodoroClock"
chmod +x "$BUNDLE_DIR/Contents/MacOS/PomodoroClock"
cp "$ICON_SRC" "$BUNDLE_DIR/Contents/Resources/AppIcon.svg"

mkdir -p "$ICONSET"
sips -s format png "$ICON_SRC" --out "$ICON_PNG" >/dev/null
sips -z 16 16 "$ICON_PNG" --out "$ICONSET/icon_16x16.png" >/dev/null
sips -z 32 32 "$ICON_PNG" --out "$ICONSET/icon_16x16@2x.png" >/dev/null
sips -z 32 32 "$ICON_PNG" --out "$ICONSET/icon_32x32.png" >/dev/null
sips -z 64 64 "$ICON_PNG" --out "$ICONSET/icon_32x32@2x.png" >/dev/null
sips -z 128 128 "$ICON_PNG" --out "$ICONSET/icon_128x128.png" >/dev/null
sips -z 256 256 "$ICON_PNG" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
sips -z 256 256 "$ICON_PNG" --out "$ICONSET/icon_256x256.png" >/dev/null
sips -z 512 512 "$ICON_PNG" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
sips -z 512 512 "$ICON_PNG" --out "$ICONSET/icon_512x512.png" >/dev/null
cp "$ICON_PNG" "$ICONSET/icon_512x512@2x.png"
iconutil -c icns "$ICONSET" -o "$BUNDLE_DIR/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET" "$ICON_PNG"

cat > "$BUNDLE_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleExecutable</key>
    <string>PomodoroClock</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon.icns</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_IDENTIFIER</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.1</string>
    <key>CFBundleVersion</key>
    <string>$BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <false/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSUserNotificationUsageDescription</key>
    <string>${APP_NAME}需要在专注或休息阶段结束时提醒你。</string>
</dict>
</plist>
PLIST

printf "APPL????" > "$BUNDLE_DIR/Contents/PkgInfo"
xattr -cr "$BUNDLE_DIR"
touch "$BUNDLE_DIR" "$BUNDLE_DIR/Contents/Info.plist" "$BUNDLE_DIR/Contents/Resources/AppIcon.icns"
codesign --force --deep --sign - --timestamp=none "$BUNDLE_DIR" >/dev/null
codesign --verify --deep --strict --verbose=2 "$BUNDLE_DIR" >/dev/null

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$LSREGISTER" ]]; then
  "$LSREGISTER" -f "$BUNDLE_DIR" >/dev/null 2>&1 || true
fi

echo "$APP_NAME 已更新：$ROOT_DIR/$BUNDLE_DIR"
