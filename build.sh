#!/usr/bin/env bash
# 构建「识屏答题」(.app)：原生 Swift / AppKit / SwiftUI，无第三方 Swift 依赖。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD="$ROOT/.build"
APP="$ROOT/build/ScreenAnswer.app"
ARCH="$(uname -m)"
TARGET="${ARCH}-apple-macosx14.0"
OPT_FLAG="-O"
if [[ "${SA_DEBUG_BUILD:-0}" == "1" ]]; then OPT_FLAG="-Onone"; fi

mkdir -p "$BUILD/tmp" "$BUILD/modulecache"
export TMPDIR="$BUILD/tmp"
rm -f "$BUILD"/modulecache/*.lock "$BUILD"/modulecache/*.lock-* 2>/dev/null || true

echo "==> 准备图标"
if [[ ! -f "$ROOT/Resources/AppIcon.icns" || "$ROOT/Tools/make-icon.swift" -nt "$ROOT/Resources/AppIcon.icns" ]]; then
  (cd "$ROOT" && swiftc -O -module-cache-path "$BUILD/modulecache" Tools/make-icon.swift -o "$BUILD/make-icon" && "$BUILD/make-icon" >/dev/null)
fi

echo "==> 清理旧产物"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

SOURCES=()
while IFS= read -r file; do
  SOURCES+=("$file")
done < <(find "$ROOT/Sources" -name '*.swift' | sort)

echo "==> 编译 $ARCH / macOS 14.0+（${#SOURCES[@]} 个源文件，$OPT_FLAG）"
swiftc \
  -swift-version 5 \
  "$OPT_FLAG" \
  -target "$TARGET" \
  -module-cache-path "$BUILD/modulecache" \
  -framework AppKit \
  -framework SwiftUI \
  -framework Combine \
  -framework ScreenCaptureKit \
  -framework Vision \
  -framework WebKit \
  -framework Security \
  -framework Carbon \
  -framework ServiceManagement \
  -framework ImageIO \
  "${SOURCES[@]}" \
  -o "$APP/Contents/MacOS/ScreenAnswer"

echo "==> 编译本地 OCR 助手"
swiftc \
  -swift-version 5 \
  "$OPT_FLAG" \
  -target "$TARGET" \
  -module-cache-path "$BUILD/modulecache" \
  -framework Foundation \
  -framework Vision \
  -framework ImageIO \
  -framework CoreGraphics \
  "$ROOT/Tools/ocr-helper.swift" \
  -o "$APP/Contents/MacOS/ocr-helper"

cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp -R "$ROOT/Resources/WebAssets" "$APP/Contents/Resources/WebAssets"

{
  echo "name: 识屏答题 (ScreenAnswer)"
  echo "version: 1.0.0"
  echo "built:  $(date '+%Y-%m-%d %H:%M:%S')"
  echo "arch:   $ARCH"
  echo "swift:  $(swiftc --version 2>/dev/null | head -1)"
} > "$APP/Contents/Resources/build-info.txt"

echo "==> 本地签名（ad-hoc）"
codesign --force --sign - "$APP" >/dev/null 2>&1 || echo "   （跳过签名，不影响本机运行）"

echo "==> 完成: $APP"
