#!/usr/bin/env bash
# 构建并安装到当前用户的「应用程序」文件夹（~/Applications/识屏答题.app），然后启动。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP="$ROOT/build/ScreenAnswer.app"
DEST_DIR="$HOME/Applications"
DEST="$DEST_DIR/识屏答题.app"

"$ROOT/build.sh"

mkdir -p "$DEST_DIR"

# 退出旧版本（只匹配本应用的可执行文件）
pkill -f "识屏答题.app/Contents/MacOS/ScreenAnswer" >/dev/null 2>&1 || true
pkill -f "ScreenAnswer.app/Contents/MacOS/ScreenAnswer" >/dev/null 2>&1 || true

rm -rf "$DEST"
ditto "$APP" "$DEST"
# 重新签名，确保复制后签名有效
codesign --force --sign - "$DEST" >/dev/null 2>&1 || true

open "$DEST"
echo "已安装并启动：$DEST"
echo "首次使用：请按界面提示授予「屏幕录制」权限，并在设置中填写 DeepSeek API Key。"
