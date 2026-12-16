#!/usr/bin/env bash
# 构建并启动开发目录里的应用。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP="$ROOT/build/ScreenAnswer.app"

if [[ ! -d "$APP" || "${SA_REBUILD:-0}" == "1" ]]; then
  "$ROOT/build.sh"
fi

pkill -f "ScreenAnswer.app/Contents/MacOS/ScreenAnswer" >/dev/null 2>&1 || true
open "${APP}" --args "$@"
echo "已启动识屏答题，请查看屏幕中央的识别框和菜单栏图标。"
