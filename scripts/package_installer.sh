#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="HUAWEI GoPlay.app"
APP_BUNDLE="$DIST_DIR/$APP_NAME"
CLI_BIN="$DIST_DIR/goplay-cli"

cd "$ROOT_DIR"

echo "[1/5] Building HUAWEI GoPlay.app and goplay-cli..."
"$ROOT_DIR/scripts/build_app.sh"

codesign --verify --deep --strict "$APP_BUNDLE"

VERSION="0.2.1"
if [ -f "$APP_BUNDLE/Contents/Info.plist" ]; then
    VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_BUNDLE/Contents/Info.plist" 2>/dev/null || echo "0.2.1")"
fi

DMG_OUT="$DIST_DIR/HUAWEI-GoPlay-macOS-${VERSION}.dmg"
PKG_OUT="$DIST_DIR/HUAWEI-GoPlay-macOS-${VERSION}.pkg"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/huawei-goplay-pkg.XXXXXX")"
cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

# ------------------------------------------------------------------------------
# DMG Staging
# ------------------------------------------------------------------------------
echo "[2/5] Staging DMG contents..."
DMG_STAGE="$TMP_DIR/dmg-stage"
mkdir -p "$DMG_STAGE"
ditto "$APP_BUNDLE" "$DMG_STAGE/$APP_NAME"
ln -s /Applications "$DMG_STAGE/Applications"

cat > "$DMG_STAGE/安装与权限说明.txt" << 'EOF'
HUAWEI GoPlay macOS 安装与使用说明
====================================

一、安装步骤
1. 将 “HUAWEI GoPlay.app” 拖入右侧 “Applications（应用程序）” 文件夹完成安装。
2. 如需命令行工具，也可运行同目录安装包（.pkg），会自动将 app 安装至 /Applications，并把命令行工具 goplay-cli 安装到 /usr/local/bin/goplay-cli。

二、首次运行（Gatekeeper 本地签名提示）
由于本应用为本地证书签名构建（未经过 Apple 公证），首次在“应用程序”中打开时若提示“无法验证开发者”：
- 请在 Finder 中右键（或按住 Control 键点击）“HUAWEI GoPlay.app” -> 选择“打开”，在弹窗中确认“打开”；
- 或打开“系统设置 -> 隐私与安全性”，在底部点击“仍要打开”。

三、系统权限说明（支持星闪接收器 / USB 有线 / 蓝牙三模）
1. 蓝牙连接（BLE GATT）：
   - 先在 macOS“系统设置 -> 蓝牙”中配对并连接华为星跃鼠标；
   - 首次通过蓝牙连接时允许 HUAWEI GoPlay 使用“蓝牙”权限即可，无需授予“输入监控”。
2. 星闪接收器 / USB 有线连接：
   - 接收器与有线接口包含键盘控制集合，macOS 需要授予“输入监控”权限后才能读写配置；
   - 打开 App 后点击“前往系统设置”，在“系统设置 -> 隐私与安全性 -> 输入监控”中开启 “HUAWEI GoPlay” 开关（使用 goplay-cli 时需允许对应终端）。
3. 覆盖更新不再丢失授权（重要）：
   - v0.2.0 起已改用固定本地代码签名证书（稳定 Designated Requirement），同机后续重新编译并覆盖安装时，macOS“输入监控”授权将持久保留，无需反复重授。
   - 若您是从 v0.1.0（旧版 Ad-hoc 签名）升级而来，仅需在“输入监控”列表中选中旧的 HUAWEI GoPlay 点击“-”移除后再点“+”重新添加一次，之后更新将永久生效。

支持设备（VID 0x12D1）：
- 华为星跃鼠标 GT（专业版）：CD28（USB 有线 0x10DC / 星闪接收器 0x10DD / 蓝牙 BLE）
- 华为星跃鼠标 GT（竞技版）：CD28S（USB 有线 0x10DA / 星闪接收器 0x10DB / 蓝牙 BLE）
EOF

echo "[3/5] Creating compressed DMG ($DMG_OUT)..."
rm -f "$DMG_OUT"
hdiutil create \
    -volname "HUAWEI GoPlay" \
    -srcfolder "$DMG_STAGE" \
    -ov \
    -format UDZO \
    "$DMG_OUT"

# ------------------------------------------------------------------------------
# PKG Staging (Component + Product Archive)
# ------------------------------------------------------------------------------
echo "[4/5] Staging PKG payload (/Applications + /usr/local/bin/goplay-cli)..."
PKG_ROOT="$TMP_DIR/pkg-root"
PKG_RES="$TMP_DIR/pkg-res"
COMPONENTS_PLIST="$TMP_DIR/components.plist"
COMPONENT_PKG="$TMP_DIR/component.pkg"
DIST_XML="$TMP_DIR/distribution.xml"

mkdir -p "$PKG_ROOT/Applications" "$PKG_ROOT/usr/local/bin" "$PKG_RES"
ditto "$APP_BUNDLE" "$PKG_ROOT/Applications/$APP_NAME"
cp "$CLI_BIN" "$PKG_ROOT/usr/local/bin/goplay-cli"
chmod 755 "$PKG_ROOT/usr/local/bin/goplay-cli"

pkgbuild --analyze --root "$PKG_ROOT" "$COMPONENTS_PLIST"
if /usr/libexec/PlistBuddy -c "Print :0:BundleIsRelocatable" "$COMPONENTS_PLIST" >/dev/null 2>&1; then
    /usr/libexec/PlistBuddy -c "Set :0:BundleIsRelocatable false" "$COMPONENTS_PLIST"
else
    /usr/libexec/PlistBuddy -c "Add :0:BundleIsRelocatable bool false" "$COMPONENTS_PLIST"
fi

pkgbuild \
    --root "$PKG_ROOT" \
    --component-plist "$COMPONENTS_PLIST" \
    --identifier "com.local.huawei-goplay-mac.pkg" \
    --version "$VERSION" \
    --install-location "/" \
    "$COMPONENT_PKG"

cat > "$PKG_RES/welcome.html" << EOF
<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8">
<style>
body { font-family: -apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif; color: #1a1a1a; line-height: 1.6; padding: 12px; }
h1 { font-size: 20px; margin-bottom: 8px; }
p { font-size: 13px; color: #444; }
ul { font-size: 13px; padding-left: 18px; }
</style>
</head>
<body>
<h1>安装 HUAWEI GoPlay macOS (v${VERSION})</h1>
<p>本安装程序将为您的 Mac 安装华为星跃鼠标（CD28 / CD28S）控制软件及命令行工具：</p>
<ul>
<li>桌面客户端：<code>/Applications/HUAWEI GoPlay.app</code></li>
<li>命令行工具：<code>/usr/local/bin/goplay-cli</code></li>
</ul>
<p>支持通过星闪接收器（NearLink Dongle）、USB 有线或蓝牙（BLE GATT）实时查看电量、修改 DPI 档位、回报率、静默高度（LOD）、按键映射与板载配置文件。</p>
</body>
</html>
EOF

cat > "$PKG_RES/conclusion.html" << 'EOF'
<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8">
<style>
body { font-family: -apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif; color: #1a1a1a; line-height: 1.6; padding: 12px; }
h1 { font-size: 20px; margin-bottom: 8px; }
p { font-size: 13px; color: #444; }
ol { font-size: 13px; padding-left: 18px; }
</style>
</head>
<body>
<h1>安装完成</h1>
<p>已成功将 <b>HUAWEI GoPlay.app</b> 安装至 <b>/Applications</b>，并将 <b>goplay-cli</b> 安装至 <b>/usr/local/bin/goplay-cli</b>。</p>
<ol>
<li>若首次打开提示“无法验证开发者”，请在 Finder 中右键点击 App 并选择“打开”，或在“系统设置 -> 隐私与安全性”点击“仍要打开”。</li>
<li><b>蓝牙模式</b>：先在 macOS 系统蓝牙中配对鼠标，启动应用后允许“蓝牙”权限即可直接使用（无需输入监控）。</li>
<li><b>星闪接收器 / USB 有线模式</b>：请前往<b>系统设置 -> 隐私与安全性 -> 输入监控</b>允许 <b>HUAWEI GoPlay</b>。若是从旧版（Ad-hoc 签名）升级，请先选中旧条目点击“<b>-</b>”移除后再“<b>+</b>”重新添加一次；新版本已采用固定本地签名，后续覆盖更新不会再失效。</li>
</ol>
</body>
</html>
EOF

cat > "$DIST_XML" << EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
    <title>HUAWEI GoPlay macOS</title>
    <welcome file="welcome.html" mime-type="text/html" />
    <conclusion file="conclusion.html" mime-type="text/html" />
    <options customize="never" require-scripts="false" allow-external-scripts="false" />
    <domains enable_anywhere="false" enable_currentUserHome="false" enable_localSystem="true" />
    <choices-outline>
        <line choice="default">
            <line choice="com.local.huawei-goplay-mac.pkg" />
        </line>
    </choices-outline>
    <choice id="default" />
    <choice id="com.local.huawei-goplay-mac.pkg" visible="false">
        <pkg-ref id="com.local.huawei-goplay-mac.pkg" />
    </choice>
    <pkg-ref id="com.local.huawei-goplay-mac.pkg" version="${VERSION}" onConclusion="none">component.pkg</pkg-ref>
</installer-gui-script>
EOF

echo "[5/5] Building product installer PKG ($PKG_OUT)..."
rm -f "$PKG_OUT"
productbuild \
    --distribution "$DIST_XML" \
    --resources "$PKG_RES" \
    --package-path "$TMP_DIR" \
    "$PKG_OUT"

echo ""
echo "Packaging complete:"
ls -lh "$APP_BUNDLE" "$DMG_OUT" "$PKG_OUT"
