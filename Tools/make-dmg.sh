#!/usr/bin/env bash
# 把 build/ScreenAnswer.app 打包成可直接拖拽安装的 DMG。
# 用法：./Tools/make-dmg.sh
# 生成：项目根目录 & dist/ 下的「识屏答题-v<版本>-<架构>.dmg」
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/build/ScreenAnswer.app"
if [[ ! -d "$APP" ]]; then
  echo "找不到 $APP，请先运行 ./build.sh" >&2
  exit 1
fi

PLIST="$APP/Contents/Info.plist"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST" 2>/dev/null || echo 1.0.0)"
ARCH="$(lipo -archs "$APP/Contents/MacOS/ScreenAnswer" 2>/dev/null | awk '{print $1}')"
[[ -n "$ARCH" ]] || ARCH="$(uname -m)"
DMG_NAME="识屏答题-v${VERSION}-${ARCH}.dmg"
FINAL="$ROOT/$DMG_NAME"
DIST="$ROOT/dist"
VOL_NAME="识屏答题"

WORK="$(mktemp -d "/tmp/screenanswer-dmg.XXXXXX")"
STAGE="$WORK/stage"
RW="$WORK/rw.dmg"
MOUNT="$WORK/mount"
cleanup() {
  if [[ -d "$MOUNT" ]] && mount | grep -qF "on $MOUNT "; then
    hdiutil detach "$MOUNT" >/dev/null 2>&1 || true
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT

echo "==> 准备内容"
mkdir -p "$STAGE" "$MOUNT"
ditto "$APP" "$STAGE/识屏答题.app"
xattr -cr "$STAGE/识屏答题.app" 2>/dev/null || true
ln -s /Applications "$STAGE/Applications"

cat > "$STAGE/使用说明.txt" <<'EOF'
识屏答题（ScreenAnswer）— 安装与使用
====================================

【安装】
1. 把「识屏答题」拖到右侧的 Applications（应用程序）文件夹。
2. 到「应用程序」里双击「识屏答题」。
   · 如果提示“无法验证开发者 / 无法打开”：
     右键点击应用 → 打开 → 打开；
     或到 系统设置 › 隐私与安全性 中点击“仍要打开”。
3. 首次启动会弹出屏幕录制授权提示：
   点「打开系统设置」→ 在 隐私与安全性 › 录屏与系统录音 中打开「识屏答题」。
   · 列表里没有它：点列表下方「+」，选择「应用程序」里的识屏答题.app。
   · 开关打开后又弹回：先用「−」删除旧条目，再用「+」重新添加并开启。
   · 授权后若状态未更新，退出并重新打开一次应用。
4. 点「填写 API Key / 去填写」，粘贴你自己的 DeepSeek API Key
   （输入框右侧有「粘贴」按钮），点「测试连接」。
5. 把识别框拖到题目上，点击「解答」或按 ⌥⌘R。

【系统要求】
macOS 14.0 或更高版本；Apple Silicon（M 系列芯片）。
Intel Mac 请使用源码包在目标 Mac 上重新编译安装。

【API Key】
需要你自己在 https://platform.deepseek.com/api_keys 创建。
应用不包含任何人的 Key，API 调用费用计入你自己的 DeepSeek 账户。

【快捷键】
⌥⌘R：识别并解答 / 停止生成
⌥⌘B：显示或隐藏识别框
菜单栏右上角有「识屏」菜单；退出后不会自动重启。
EOF

echo "==> 创建可写磁盘映像"
hdiutil create -quiet -volname "$VOL_NAME" -srcfolder "$STAGE" -ov -format UDRW -fs HFS+ "$RW"

echo "==> 挂载并设置卷图标"
hdiutil attach -quiet -noverify -noautoopen -mountpoint "$MOUNT" "$RW"
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
  cp "$ROOT/Resources/AppIcon.icns" "$MOUNT/.VolumeIcon.icns"
  SetFile -a C "$MOUNT" 2>/dev/null || true
fi
sync
hdiutil detach -quiet "$MOUNT"

echo "==> 压缩为只读 DMG"
rm -f "$FINAL"
hdiutil convert -quiet "$RW" -format UDZO -imagekey zlib-level=9 -o "$FINAL"

echo "==> 校验"
hdiutil verify -quiet "$FINAL"

echo "==> 复制一份到 dist/"
mkdir -p "$DIST"
cp -f "$FINAL" "$DIST/$DMG_NAME"

SIZE="$(du -h "$FINAL" | awk '{print $1}')"
echo "完成：$FINAL（$SIZE）"
echo "副本：$DIST/$DMG_NAME"
