#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/HUAWEI GoPlay.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

APP_BUNDLE_ID="com.local.huawei-goplay-mac"
CLI_BUNDLE_ID="com.local.huawei-goplay-cli"

SIGN_DIR="${GOPLAY_SIGN_DIR:-$HOME/Library/Application Support/HUAWEI GoPlay macOS}"
SIGN_KEYCHAIN="${GOPLAY_SIGN_KEYCHAIN:-$SIGN_DIR/signing.keychain-db}"
SIGN_PASS_FILE="$SIGN_DIR/.signing-passphrase"
SIGN_CERT_CN="${GOPLAY_SIGN_CN:-HUAWEI GoPlay Local Code Signing}"

SIGN_TMP_DIR=""
cleanup() {
    if [ -n "$SIGN_TMP_DIR" ] && [ -d "$SIGN_TMP_DIR" ]; then
        rm -rf "$SIGN_TMP_DIR"
    fi
}
trap cleanup EXIT

resolve_signing_args() {
    SIGN_IDENTITY=""
    SIGN_KEYCHAIN_ARG=()

    if [ -n "${GOPLAY_SIGN_IDENTITY:-}" ]; then
        SIGN_IDENTITY="$GOPLAY_SIGN_IDENTITY"
        if [ -n "${GOPLAY_SIGN_KEYCHAIN:-}" ]; then
            SIGN_KEYCHAIN_ARG=(--keychain "$GOPLAY_SIGN_KEYCHAIN")
        fi
        echo "Using caller-specified signing identity: $SIGN_IDENTITY"
        return 0
    fi

    if [ "${GOPLAY_ALLOW_ADHOC:-0}" = "1" ]; then
        SIGN_IDENTITY="-"
        echo "WARNING: GOPLAY_ALLOW_ADHOC=1 set; using ad-hoc signing (macOS Input Monitoring TCC will reset on rebuild)."
        return 0
    fi

    mkdir -p "$SIGN_DIR"
    chmod 700 "$SIGN_DIR"

    local sign_pass=""
    if [ -f "$SIGN_PASS_FILE" ]; then
        sign_pass="$(cat "$SIGN_PASS_FILE")"
    else
        sign_pass="$(openssl rand -hex 32)"
        (
            umask 077
            printf '%s' "$sign_pass" > "$SIGN_PASS_FILE"
        )
        chmod 600 "$SIGN_PASS_FILE"
    fi

    if [ ! -f "$SIGN_KEYCHAIN" ]; then
        security create-keychain -p "$sign_pass" "$SIGN_KEYCHAIN"
        security set-keychain-settings "$SIGN_KEYCHAIN"
    fi
    security unlock-keychain -p "$sign_pass" "$SIGN_KEYCHAIN"

    local existing_hash=""
    existing_hash="$(security find-certificate -c "$SIGN_CERT_CN" -Z "$SIGN_KEYCHAIN" 2>/dev/null | awk '/^SHA-1 hash:/ {print $3; exit}' || true)"
    if [ -n "$existing_hash" ] && security find-identity -p codesigning "$SIGN_KEYCHAIN" 2>/dev/null | grep -qi "$existing_hash"; then
        SIGN_IDENTITY="$existing_hash"
        SIGN_KEYCHAIN_ARG=(--keychain "$SIGN_KEYCHAIN")
        echo "Using persistent local signing identity: $SIGN_CERT_CN ($SIGN_IDENTITY)"
        return 0
    fi

    echo "Generating persistent local code-signing certificate in: $SIGN_KEYCHAIN"
    SIGN_TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/huawei-goplay-sign.XXXXXX")"
    chmod 700 "$SIGN_TMP_DIR"

    local p12_pass
    p12_pass="$(openssl rand -hex 16)"

    cat > "$SIGN_TMP_DIR/openssl.cnf" << EOF
[req]
distinguished_name = dn
x509_extensions = v3_codesign
prompt = no

[dn]
CN = $SIGN_CERT_CN
O = HUAWEI GoPlay macOS Local Build

[v3_codesign]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
subjectKeyIdentifier = hash
EOF

    openssl req -x509 -newkey rsa:2048 -nodes \
        -keyout "$SIGN_TMP_DIR/key.pem" \
        -out "$SIGN_TMP_DIR/cert.pem" \
        -days 3650 \
        -config "$SIGN_TMP_DIR/openssl.cnf" >/dev/null 2>&1

    openssl pkcs12 -export \
        -inkey "$SIGN_TMP_DIR/key.pem" \
        -in "$SIGN_TMP_DIR/cert.pem" \
        -out "$SIGN_TMP_DIR/identity.p12" \
        -passout "pass:$p12_pass" >/dev/null 2>&1

    security import "$SIGN_TMP_DIR/identity.p12" \
        -k "$SIGN_KEYCHAIN" \
        -P "$p12_pass" \
        -T /usr/bin/codesign \
        -T /usr/bin/security >/dev/null

    security set-key-partition-list \
        -S apple-tool:,apple:,codesign: \
        -s -k "$sign_pass" "$SIGN_KEYCHAIN" >/dev/null

    existing_hash="$(security find-certificate -c "$SIGN_CERT_CN" -Z "$SIGN_KEYCHAIN" 2>/dev/null | awk '/^SHA-1 hash:/ {print $3; exit}' || true)"
    if [ -z "$existing_hash" ]; then
        echo "ERROR: Failed to locate generated code-signing certificate in $SIGN_KEYCHAIN" >&2
        exit 1
    fi

    SIGN_IDENTITY="$existing_hash"
    SIGN_KEYCHAIN_ARG=(--keychain "$SIGN_KEYCHAIN")
    echo "Created persistent local signing identity: $SIGN_CERT_CN ($SIGN_IDENTITY)"
}

GOPLAY_ARCHS="${GOPLAY_ARCHS:-universal}"
BUILD_ARCH_ARGS=()
case "$GOPLAY_ARCHS" in
    universal)
        BUILD_ARCH_ARGS=(--arch arm64 --arch x86_64)
        ;;
    native)
        BUILD_ARCH_ARGS=()
        ;;
    arm64|x86_64)
        BUILD_ARCH_ARGS=(--arch "$GOPLAY_ARCHS")
        ;;
    *)
        echo "ERROR: Unsupported GOPLAY_ARCHS='$GOPLAY_ARCHS' (expected: universal | native | arm64 | x86_64)" >&2
        exit 1
        ;;
esac

cd "$ROOT_DIR"

echo "[1/4] Building release targets with SwiftPM (GOPLAY_ARCHS=$GOPLAY_ARCHS)..."
swift build -c release ${BUILD_ARCH_ARGS[@]+"${BUILD_ARCH_ARGS[@]}"}

BIN_DIR="$(swift build -c release ${BUILD_ARCH_ARGS[@]+"${BUILD_ARCH_ARGS[@]}"} --show-bin-path)"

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
    <string>0.2.1</string>
    <key>CFBundleVersion</key>
    <string>3</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSInputMonitoringUsageDescription</key>
    <string>需要“输入监控”权限以访问华为星跃鼠标的 USB HID 厂商控制通道（读取电量、DPI、回报率并写入板载配置）。</string>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>需要“蓝牙”权限以通过低功耗蓝牙 (BLE GATT) 连接华为星跃鼠标（读取电量、DPI、静默高度并写入板载配置与按键映射）。</string>
</dict>
</plist>
EOF

echo "[3/4] Copying & signing release goplay-cli..."
resolve_signing_args

rm -f "$DIST_DIR/goplay-cli"
cp "$BIN_DIR/goplay-cli" "$DIST_DIR/goplay-cli"
chmod +x "$DIST_DIR/goplay-cli"
codesign --force "${SIGN_KEYCHAIN_ARG[@]}" --sign "$SIGN_IDENTITY" --identifier "$CLI_BUNDLE_ID" "$DIST_DIR/goplay-cli"

echo "[4/4] Signing & verifying HUAWEI GoPlay.app..."
codesign --force --deep "${SIGN_KEYCHAIN_ARG[@]}" --sign "$SIGN_IDENTITY" --identifier "$APP_BUNDLE_ID" "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"
touch "$APP_BUNDLE"

echo "Done!"
echo "  App: $APP_BUNDLE"
echo "  CLI: $DIST_DIR/goplay-cli"
APP_ARCH_INFO="$(lipo -info "$MACOS_DIR/GoPlayApp")"
CLI_ARCH_INFO="$(lipo -info "$DIST_DIR/goplay-cli")"
echo "  Architectures:"
echo "    $APP_ARCH_INFO"
echo "    $CLI_ARCH_INFO"
if [ "$GOPLAY_ARCHS" = "universal" ]; then
    for arch in arm64 x86_64; do
        if [[ "$APP_ARCH_INFO" != *"$arch"* ]] || [[ "$CLI_ARCH_INFO" != *"$arch"* ]]; then
            echo "ERROR: Universal build missing expected architecture '$arch'" >&2
            exit 1
        fi
    done
fi
echo "  Designated Requirement:"
codesign -d -r- "$APP_BUNDLE" 2>&1 | sed 's/^/    /'
