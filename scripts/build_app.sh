#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/HUAWEI GoPlay.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

cd "$ROOT_DIR"

echo "[1/4] Building release targets with SwiftPM..."
swift build -c release --product GoPlayApp
swift build -c release --product goplay-cli

BIN_DIR="$(swift build -c release --show-bin-path)"

echo "[2/4] Assembling HUAWEI GoPlay.app..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_DIR/GoPlayApp" "$MACOS_DIR/GoPlayApp"
chmod +x "$MACOS_DIR/GoPlayApp"

SRC_RES_DIR="$ROOT_DIR/Sources/GoPlayApp/Resources"
if [ -f "$SRC_RES_DIR/AppIcon.icns" ]; then
    cp "$SRC_RES_DIR/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi
cp "$SRC_RES_DIR"/*.png "$RESOURCES_DIR/"

cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>GoPlayApp</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.huawei-goplay-mac</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>HUAWEI GoPlay</string>
    <key>CFBundleDisplayName</key>
    <string>HUAWEI GoPlay</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSInputMonitoringUsageDescription</key>
    <string>需要“输入监控”权限以访问华为星跃鼠标的 USB HID 厂商控制通道（读取电量、DPI、回报率并写入板载配置）。</string>
</dict>
</plist>
EOF

echo "[3/4] Copying release goplay-cli..."
rm -f "$DIST_DIR/goplay-cli"
cp "$BIN_DIR/goplay-cli" "$DIST_DIR/goplay-cli"
chmod +x "$DIST_DIR/goplay-cli"
codesign --force --sign - "$DIST_DIR/goplay-cli"

echo "[4/4] Ad-hoc signing HUAWEI GoPlay.app..."
codesign --force --deep --sign - "$APP_BUNDLE"
touch "$APP_BUNDLE"

echo "Done!"
echo "  App: $APP_BUNDLE"
echo "  CLI: $DIST_DIR/goplay-cli"
