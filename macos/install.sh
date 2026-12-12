#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

./build.sh release

DEST="/Applications"
if [ ! -w "$DEST" ]; then
    DEST="$HOME/Applications"
    mkdir -p "$DEST"
fi

pkill -f "Swallow.app/Contents/MacOS/Swallow" 2>/dev/null || true
rm -rf "$DEST/Swallow.app"
cp -R dist/Swallow.app "$DEST/"
open "$DEST/Swallow.app" 2>/dev/null || { sleep 0.6; open "$DEST/Swallow.app"; }

echo "已安装到 $DEST/Swallow.app"
echo "首次启动请在系统设置中授予「屏幕录制」权限，然后重启 Swallow。"
echo "如果之前安装过：本地 ad-hoc 签名会随构建变化，请先在「屏幕录制」列表移除旧条目，再重新授权。"
