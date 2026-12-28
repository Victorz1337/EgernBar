#!/bin/bash
# 编译 release 版，并打包成已签名的 build/EgernBar.app
#
# 默认使用本机临时签名（ad-hoc），自己编译自己用无需开发者账号。
# 如果有开发者证书：CODESIGN_IDENTITY="Developer ID Application: …" ./scripts/build.sh
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/EgernBar.app"
IDENTITY="${CODESIGN_IDENTITY:--}"

echo "▸ 编译"
swift build -c release
BIN="$(swift build -c release --show-bin-path)"

echo "▸ 生成图标"
"$BIN/IconTool" iconset "$BIN/AppIcon.iconset"

echo "▸ 打包"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/EgernBar" "$APP/Contents/MacOS/EgernBar"
cp scripts/Info.plist "$APP/Contents/Info.plist"
iconutil --convert icns --output "$APP/Contents/Resources/AppIcon.icns" "$BIN/AppIcon.iconset"
plutil -lint -s "$APP/Contents/Info.plist"
touch "$APP"  # 更新修改时间，否则系统会继续显示缓存里的旧图标

echo "▸ 签名并验签"
codesign --force --options runtime --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

echo "✓ 完成：$APP"
