# 识屏答题（ScreenAnswer）· macOS 版本

**平台：macOS 14.0+ · 预编译包：Apple Silicon（arm64）· 原生 Swift / AppKit / SwiftUI 菜单栏应用**

为 Mac 打造的原生菜单栏应用：在屏幕上放一个**独立、随时可调的识别框**，框住题目、图表或任意文字，点击「解答」或按 `⌥⌘R`，应用会截取框内画面，交给 DeepSeek 视觉模型识别、思考并给出答案。答案面板支持流式输出、公式/表格渲染、继续追问、历史记录与自动识别。

![主界面](docs/screenshot-main.png)

> 截图来自 macOS 版本的真实运行界面：识别框（青色描边）+ 工具栏 + 右侧答案面板；框内为演示题目窗口，回答由本地 mock DeepSeek 服务生成，用于展示界面与渲染效果。

## 下载安装（macOS）

本仓库是 **macOS 版本**。已打包好的安装文件在 [GitHub Releases](https://github.com/Ma-yucheng/screen-answer-mac/releases/latest)：

| 文件 | 用途 |
| --- | --- |
| `ScreenAnswer-v1.0.0-arm64.dmg` | 双击挂载，把「识屏答题」拖进 Applications（应用程序）即可安装，适合 Apple Silicon Mac |
| `ScreenAnswer-macOS-arm64.zip` | 解压后双击 `安装.command`，一键安装到 `~/Applications` 并自动清除隔离属性 |
| `ScreenAnswer-source-v1.0.0.zip` | 源码压缩包（没有 git 也可下载）；Intel Mac 也可在目标 Mac 上用 `./install.sh` 重新编译 |

要求：**macOS 14.0 及以上**；预编译包仅支持 **Apple Silicon（M 系列芯片）**。首次打开如果被 Gatekeeper 拦截，请右键应用 → 打开 → 打开（或到 系统设置 › 隐私与安全性 点「仍要打开」）。

> 这里只提供 macOS 版本，Windows / Linux 版本不在本仓库中。

## 功能

- **独立的可调识别框**
  - 4 条边 + 4 个角都是可拖拽手柄，可自由调整大小；按住工具栏最左侧的三横线手柄可移动整个识别框。
  - 位置、大小自动记住；支持主题色（极光青 / 薄荷绿 / 紫罗兰 / 落日橙 / 樱花粉）、线条粗细（2–6 px）、显示/隐藏和一键重置。
  - 识别框的边框和工具栏由独立小窗口组成，**框内不覆盖任何窗口**，所以框内内容仍可正常点击、滚动。
  - 识别框悬浮在其他应用和全屏应用之上；打开设置/历史/引导窗口时会自动暂时收起。
- **DeepSeek 视觉识别与数据处理**
  - 默认使用 `deepseek-flash`（支持图像输入）：把框内截图以 JPEG base64 `image_url` 形式发送到 OpenAI 兼容的 Chat Completions 接口。
  - SSE 流式输出，思考过程（`reasoning_content`）与最终答案分离显示；支持停止生成、重新解答和追问（多轮对话，图片保留在上下文中）。
  - 思考强度：`极速（不思考）` / `思考·低` / `思考·高` / `思考·最高`，映射到 `thinking` 与 `reasoning_effort` 参数。
  - 6 种回答模式：智能解答、只要答案、详细解析、中英翻译、要点总结、自定义；系统提示词、最大输出长度可改。
  - 设置里可修改 API 地址与模型名，并提供「测试连接」。
- **本地 OCR（辅助）**
  - 使用 macOS Vision 框架在独立子进程中识别框内文字，结果在答案面板中折叠显示；子进程与主应用隔离，即使 Vision 异常也不会拖垮应用。
  - 可关闭「发送截图」，只用本地 OCR 文字调用纯文本模型。
- **答案面板**
  - 独立浮窗，自动避开识别框；可拖动、放大/还原、复制全部回答、隐藏。
  - 内置 Markdown（marked）、KaTeX 公式、表格、代码块渲染与 HTML 清洗（DOMPurify）；全部资源随应用打包，不依赖外网 CDN。
  - Enter 发送追问；生成过程中可随时停止。
- **自动识别**
  - 定时截取识别框并与上一帧做亮度指纹比较，内容明显变化时自动重新解答；可调间隔（1/2/3/5/10/15/30 秒）与灵敏度（灵敏/标准/保守）。
  - 正在生成时不会重复触发；隐藏识别框或打开设置窗口会自动关闭自动识别。
- **历史记录**
  - 保留最近 40 次会话（含框选截图、OCR 文字、各轮问答），支持搜索、单条删除、清空，点击可重新打开并继续追问。
  - 数据保存在本机 `~/Library/Application Support/ScreenAnswer/`。
- **常驻与快捷键**
  - 菜单栏图标常驻；可选「登录时自动启动」（使用 `SMAppService`）。
  - 全局快捷键：`⌥⌘R` 识别并解答 / 停止生成；`⌥⌘B` 显示或隐藏识别框。
- **隐私**
  - API Key 只保存在本机应用数据目录的凭据文件（`~/Library/Application Support/ScreenAnswer/credentials.txt`，权限 0600，仅当前用户可读），不写入日志或历史文件；不使用钥匙串，避免重新安装后反复弹出钥匙串密码提示。
  - 只有点击「解答」或开启自动识别时才截屏；仅截取识别框内的画面，并排除应用自身的浮窗；截图与题目发送到你配置的 API 地址。
  - 本地 OCR 完全在本机运行。

## 从源码构建与使用

安装或构建后应用位于：

```
~/Applications/识屏答题.app
```

```bash
cd screen-answer
./install.sh          # 构建并安装到 ~/Applications/识屏答题.app，然后启动
./run.sh              # 只运行开发目录里的 build/ScreenAnswer.app
./Tools/make-dmg.sh   # 重新生成可直接拖拽安装的 DMG（输出到项目根目录和 dist/）
```

首次启动会打开「欢迎使用识屏答题」窗口，按提示完成两项准备：

1. **屏幕录制权限**：应用启动后会自动弹出系统授权提示（也可以在欢迎页点击「授权屏幕录制」）。在提示中点「打开系统设置」，然后在 `系统设置 › 隐私与安全性 › 录屏与系统录音` 中打开「识屏答题」的开关。若列表里找不到应用，重新打开应用触发一次提示，或点列表下方的「+」选择桌面上的「识屏答题.app」；若开关打开后自动弹回，先用「−」移除旧条目，再重新添加并开启。授权后如果状态没有立刻更新，请重新打开一次应用。
2. **DeepSeek API Key**：点击「去填写」，在设置中粘贴在 [DeepSeek 开放平台](https://platform.deepseek.com/api_keys) 创建的 API Key，点击「测试连接」。

然后在任意应用中把识别框拖到题目上，点击工具栏「解答」或按 `⌥⌘R`。默认调用 `https://api.deepseek.com/chat/completions`、模型 `deepseek-flash`。

> **macOS 26 / 27 权限说明**：新系统里 `CGRequestScreenCaptureAccess()` 可能不再弹窗或登记应用，本应用改用 ScreenCaptureKit 请求共享内容来触发系统授权提示并登记到「录屏与系统录音」列表。由于应用是本地 ad-hoc 签名，每次重新构建后签名会变化，macOS 需要重新授权；正式安装后再次启动不需要重复授权。

> API 接入参考：[Vision 指南](https://api-docs.deepseek.com/guides/vision/)、[Thinking Mode](https://api-docs.deepseek.com/guides/thinking_mode/)、[Models & Pricing](https://api-docs.deepseek.com/quick_start/pricing/)。当前 `deepseek-flash` 支持图像输入；`deepseek-v4-pro` 仅支持文本，需要关闭「发送截图」改用本地 OCR。

## 分享给其他人安装

- 直接分享 [GitHub Releases](https://github.com/Ma-yucheng/screen-answer-mac/releases/latest) 页面，或其中的 DMG / ZIP 文件；
- 本地运行 `./Tools/make-dmg.sh` 会在项目根目录生成 `识屏答题-v1.0.0-arm64.dmg`（并在 `dist/` 放一份副本）；`build/`、`dist/`、`.build/` 属于本地构建产物，不纳入版本库；
- 接收方安装步骤、Gatekeeper 处理和权限排查见 [docs/INSTALL.md](docs/INSTALL.md)。

> 安装包都不包含任何人的 API Key、历史记录或截图；每个使用者需要用自己的 DeepSeek API Key。预编译包没有做 Apple 公证（本地 ad-hoc 签名），DMG 拖拽安装后首次打开需要右键 → 打开（或到 系统设置 › 隐私与安全性 点「仍要打开」）；ZIP 安装脚本会自动清除下载隔离属性。

![设置窗口](docs/screenshot-settings.png)

## 识别框操作

| 操作 | 方式 |
| --- | --- |
| 移动识别框 | 按住工具栏最左侧的三横线手柄拖动 |
| 调整大小 | 拖动任意一条边或四个角 |
| 立即解答 | 工具栏「解答」/ `⌥⌘R`；生成中再次触发即停止 |
| 切换模式 | 工具栏模式下拉菜单，或 设置 › 解答设置 |
| 快速切换思考 | 工具栏「思考 / 极速」按钮 |
| 开关自动识别 | 工具栏「自动」按钮，或菜单栏 › 自动识别 |
| 隐藏识别框 | 工具栏 `×`、菜单栏，或 `⌥⌘B` |
| 重置位置与大小 | 设置 › 识别框 › 重置位置与大小 |

答案面板上可继续输入追问；顶部按钮依次为：复制全部回答、历史记录、设置、放大/还原、隐藏。生成过程中右下角按钮变为红色停止按钮。

## 目录结构

```
screen-answer/
├── build.sh / install.sh / run.sh     构建、安装、运行脚本
├── Sources/
│   ├── App/                           入口、AppDelegate、AppModel（状态/会话/自动识别）
│   ├── Model/                         枚举、消息/历史结构、识别框几何
│   ├── Services/                      DeepSeek 客户端、截屏、OCR、历史存储、本机凭据文件、快捷键、登录项
│   ├── Window/                        识别框、工具栏、答案面板、设置/历史/引导窗口控制器
│   └── UI/                            SwiftUI 视图、主题、WebView Markdown/LaTeX 渲染
├── Tools/
│   ├── make-dmg.sh                    生成可拖拽安装的 DMG
│   ├── make-icon.swift                生成应用图标
│   └── ocr-helper.swift               独立本地 OCR 子进程
├── Resources/
│   ├── Info.plist
│   ├── AppIcon.icns
│   └── WebAssets/                     内置 marked、DOMPurify、KaTeX 及字体（含许可证）
├── tests/                             mock DeepSeek 服务、演示题目窗口、测试说明
└── docs/                              README 截图、INSTALL.md 分享安装说明
```

## 构建要求与说明

- 本机 macOS 14.0+（当前为 macOS 27 / Apple Silicon，构建产物为 arm64 原生可执行文件）。
- 只需要 Xcode Command Line Tools 的 `swiftc`，不依赖 Xcode 工程或第三方 Swift 包。
- 运行时不联网获取前端资源；`Resources/WebAssets` 已内置 marked 18.4.2、DOMPurify 3.5.1、KaTeX 0.19.1。
- 应用采用 ad-hoc 本地签名，未做公证，适合本机使用；系统首次运行会要求屏幕录制权限。
- 登录项需要把应用放到 `~/Applications` 或 `/Applications` 等稳定位置；如果系统要求确认，可在 `系统设置 › 通用 › 登录项` 中允许。

## 测试

本机测试使用 `tests/mock_deepseek_server.py`（按 DeepSeek Chat Completions 的视觉、SSE、thinking 参数协议模拟）和 `tests/demo_question.swift`（演示题目窗口）。详细命令见 [tests/README.md](tests/README.md)。

已验证的场景包括：

- 识别框截图的坐标与内容正确（`SCScreenshotManager` + 排除自身窗口；截图内不含边框/工具栏，尺寸 700×420 与框一致）。
- 视觉请求发送 1 张图片；请求体包含 `model`、`stream: true`、`thinking`、`reasoning_effort` 等字段。
- SSE 流式回答、思考过程收集、停止/重试/追问；追问时图片只出现在首轮用户消息中，后续为普通多轮文本。
- 仅文字模式（不发送图片）会把本地 OCR 文本放入用户消息并令 `images: 0`。
- 自动识别在静态画面下只触发一次；题目切换后按灵敏度阈值自动再次触发。
- 历史记录的保存、缩略图、搜索/展示、重新打开及继续追问。
- API Key 无效（401）、缺少 Key、连接测试成功/失败等错误路径。
- 本地 OCR 助手在正常启动的应用中可正确识别演示题目文字。
- 界面截图检查：主流程、设置各分页、历史记录、欢迎引导、错误卡片、展开面板。

> **关于真实 DeepSeek 请求**：开发环境中没有可用的 DeepSeek API Key，因此没有用真实账号发起线上请求；以上协议行为是用本地 mock 服务验证的。请在本机设置里填入你自己的 API Key，并用「测试连接」确认。如果真实接口有字段差异，错误会显示在答案面板的错误卡片中（含 HTTP 状态和服务端消息），便于排查。

## 已知限制

- AI 生成的答案、公式和翻译可能出错或遗漏，请核对关键结论。
- 本地 OCR 仅作辅助参考：公式、手写体和复杂排版可能有误；识别框内没有清晰文字时会提示改用视觉模式。
- 屏幕录制权限、DeepSeek API 可用性、账户余额和网络状况决定功能是否可用；错误面板会给出对应提示。
- 自动识别基于亮度指纹变化，不做语义理解：动画、视频或大幅滚动可能触发；可切换为「保守」或关闭自动识别。
- 应用针对当前这台单显示器 Mac 构建与验证；多显示器/旋转屏未做完整测试。
- 全局快捷键固定为 `⌥⌘R` 与 `⌥⌘B`；如果被其他应用占用，可通过工具栏或菜单栏完成同样操作。

## 第三方组件

- [marked](https://github.com/markedjs/marked) 18.4.2 — MIT
- [DOMPurify](https://github.com/cure53/DOMPurify) 3.5.1 — Apache-2.0 / MPL-2.0
- [KaTeX](https://katex.org/) 0.19.1 — MIT

许可证文本位于 `Resources/WebAssets/LICENSE-*.txt`，并随应用打包。
