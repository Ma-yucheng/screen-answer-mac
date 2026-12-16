# 把「识屏答题」交给别人安装

有三种分发方式，按对方的情况选择：

| 方式 | 给对方什么 | 适合谁 | 对方需要做什么 |
| --- | --- | --- | --- |
| **A0. DMG 拖拽安装（最接近标准 Mac 安装体验）** | Releases 里的 `ScreenAnswer-v1.0.0-arm64.dmg`（本地打包后位于项目根目录和 `dist/`，文件名为 `识屏答题-v1.0.0-arm64.dmg`） | Apple Silicon（M 系列芯片）Mac，macOS 14+ | 双击挂载 → 拖到 Applications → 右键打开 → 授权 → 填自己的 API Key |
| **A. ZIP 一键安装** | Releases 里的 `ScreenAnswer-macOS-arm64.zip`（本地打包后位于 `dist/`，文件名为 `识屏答题-macOS-arm64.zip`） | Apple Silicon，Mac，macOS 14+；或没有 /Applications 写入权限时 | 解压 → 双击 `安装.command` → 授权 → 填自己的 API Key |
| **B. 项目源码** | 本仓库源码（Code → Download ZIP 或 `git clone`） | 想改代码，或使用 Intel Mac / 其他架构 | 安装 Xcode Command Line Tools → 在终端运行 `./install.sh` |

所有方式都不包含你的 API Key、历史记录或截图；对方需要用自己的 DeepSeek API Key。

## 方式 A0：DMG 拖拽安装（Apple Silicon）

从本仓库 [Releases](https://github.com/Ma-yucheng/screen-answer-mac/releases/latest) 下载 `ScreenAnswer-v1.0.0-arm64.dmg`（约 4 MB）发给对方；或者本地运行 `./Tools/make-dmg.sh` 自行打包。对方操作：

1. 双击 DMG 挂载，会打开安装窗口，里面是「识屏答题」「Applications（应用程序）」快捷方式和「使用说明.txt」。
2. 把 **识屏答题** 拖到 **Applications** 文件夹。
3. 打开「应用程序」，双击 **识屏答题**。
   - 如果系统提示「无法验证开发者 / 无法打开」：右键点击应用 → **打开** → **打开**；或到 **系统设置 › 隐私与安全性**，在底部点击 **仍要打开**。
   - 这是本地 ad-hoc 签名、没有 Apple 公证的预期现象，只需首次确认一次。
4. 按提示授权屏幕录制，并粘贴自己的 DeepSeek API Key（具体步骤同下方“授权与 API Key”）。

DMG 内已经带卷图标、Applications 快捷方式和「使用说明.txt」；不需要终端，也不需要 Xcode。仅支持 Apple Silicon 和 macOS 14+。若对方是 Intel Mac，请用方式 B。


## 方式 A（ZIP）：一键脚本安装（Apple Silicon）

从本仓库 Releases 下载 `ScreenAnswer-macOS-arm64.zip`，通过 AirDrop、网盘、微信/QQ 等发给对方（2.5 MB 左右）；也可以在本地打包后从 `dist/` 获取。

对方收到的操作步骤：

1. 完整解压压缩包，进入 `识屏答题-macOS-arm64` 文件夹。
   - 不要在压缩包预览里直接双击，否则脚本可能找不到旁边的 `.app`。
2. 双击 `安装.command`。
   - 如果 macOS 提示「无法打开，因为来自身份不明的开发者」，右键点击 `安装.command` → **打开** → **仍要打开**。
   - 脚本会把 `识屏答题.app` 安装到 `~/Applications/识屏答题.app`，自动清除网络下载带来的隔离属性，然后启动应用。
3. 首次启动会弹出「识屏答题想要录制此电脑的屏幕」：
   - 点 **打开系统设置**；
   - 在 **系统设置 › 隐私与安全性 › 录屏与系统录音** 中打开 **识屏答题** 的开关；
   - 如果列表里没有它：点列表下方的 **「+」**，选择桌面或 `~/Applications` 里的 `识屏答题.app`；
   - 如果开关打开后又自动弹回：先用 **「−」** 删除旧条目，再用 **「+」** 重新添加并开启；
   - 授权后如果状态没有立刻更新，退出并重新打开一次应用。
4. 回到欢迎页，点 **填写 API Key / 去填写**：
   - 在输入框右侧点击 **「粘贴」**（先复制好自己的 Key），再点 **「测试连接」**。
   - API Key 在 <https://platform.deepseek.com/api_keys> 创建，调用费用计入对方自己的 DeepSeek 账户。
5. 把识别框拖到题目上，点击 **解答** 或按 `⌥⌘R`。

系统要求：macOS 14.0 及以上；本安装包里的可执行文件是 **arm64（Apple Silicon）**。应用没有经过 Apple 公证（本地 ad-hoc 签名），所以第一次打开可能需要右键 → 打开，或者由安装脚本处理；这不影响本机使用。

> 这个预编译包只适用于 Apple Silicon。Intel Mac 请使用方式 B，在目标 Mac 上重新构建。

## 方式 B：用项目源码安装（任意架构，含 Intel）

让对方从本仓库下载源码（Code → Download ZIP、`git clone`，或 Releases 里的 `ScreenAnswer-source-v1.0.0.zip`）；本地打包好的 `dist/识屏答题-项目源码.zip` 也可以直接发送。对方需要：

1. 安装 Xcode Command Line Tools（只需要编译器，不用完整 Xcode）：

   ```bash
   xcode-select --install
   ```

2. 解压源码，打开「终端」，进入项目文件夹：

   ```bash
   cd ~/Downloads/screen-answer
   ./install.sh
   ```

   `install.sh` 会调用 `build.sh` 为当前 Mac 的 CPU 架构重新编译应用，安装到 `~/Applications/识屏答题.app` 并启动。

3. 同样完成屏幕录制授权、粘贴自己的 API Key。

源码包需要 macOS 14.0+ 和 Swift 工具链；不需要 CocoaPods、Node.js 或联网下载依赖，前端 Markdown/LaTeX 资源已经内置在 `Resources/WebAssets` 里。

## 常见问题

**对方打开时提示「应用已损坏，无法打开」？**

多数是网络传输加上了隔离属性。运行安装脚本即可自动清理；或手动执行：

```bash
xattr -dr com.apple.quarantine ~/Applications/识屏答题.app
```

**重新构建后屏幕录制权限又要求重新授权？**

因为本地构建使用 ad-hoc 签名，每次重新编译签名都会变化，macOS 会把它当成新应用。重新在「录屏与系统录音」里打开开关即可；之后不重新构建就不需要再次授权。

**对方可以用我的 API Key 吗？**

不建议，也不要把自己的 Key 发给别人或打包进应用。应用不包含 Key，每个人使用自己的 DeepSeek API Key，费用也各自承担。

**对方是 Intel Mac，能用预编译包吗？**

不能。请对方用源码包在目标 Mac 上执行 `./install.sh` 重新编译。

**对方安装后找不到应用？**

- 应用常驻在屏幕右上角菜单栏，图标旁有「识屏」二字；
- 双击桌面或 `~/Applications` 里的 `识屏答题.app` 会重新显示识别框；
- 退出方式：菜单栏「识屏」→ 退出识屏答题，不会自动重启。
