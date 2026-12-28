#!/bin/bash
# 构建并安装到 /Applications/EgernBar.app
#
# 旧版本会移到废纸篓，不会直接删除。不会替你打开“开机自动启动”。
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/EgernBar.app"
TARGET="/Applications/EgernBar.app"

./scripts/build.sh

WAS_RUNNING=false
if pgrep -xq EgernBar; then
    echo "▸ 退出正在运行的 EgernBar"
    WAS_RUNNING=true
    pkill -x EgernBar
    for _ in {1..50}; do pgrep -xq EgernBar || break; sleep 0.1; done
fi

if [ -e "$TARGET" ]; then
    echo "▸ 旧版本移到废纸篓"
    if command -v trash >/dev/null; then
        trash "$TARGET"
    else
        mv "$TARGET" "$HOME/.Trash/EgernBar $(date +%Y-%m-%d\ %H.%M.%S).app"
    fi
fi

echo "▸ 安装到 $TARGET"
ditto "$APP" "$TARGET"
codesign --verify --deep --strict --verbose=2 "$TARGET"

if $WAS_RUNNING; then
    open "$TARGET"
    echo "✓ 已更新并重新打开"
else
    echo "✓ 已安装。打开方式：在“应用程序”中双击 EgernBar，或运行 open $TARGET"
fi
