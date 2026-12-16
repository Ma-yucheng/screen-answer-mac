import SwiftUI
import AppKit

func openExternalURL(_ string: String) {
    guard let url = URL(string: string) else { return }
    NSWorkspace.shared.open(url)
}

struct SettingsPageHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .foregroundStyle(SATheme.text)
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(SATheme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 2)
    }
}

private func fieldLabel(_ text: String) -> some View {
    Text(text)
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(SATheme.textSecondary)
}

// MARK: - API 与模型

final class APIKeyLocalState: ObservableObject {
    @Published var revealKey = false
    @Published var pasteHint: String?
}

struct APISettingsTab: View {
    @ObservedObject var model: AppModel
    @StateObject private var local = APIKeyLocalState()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsPageHeader(title: "API 与模型", subtitle: "接入 DeepSeek，用视觉模型直接读图并处理内容")

            SettingsCard(title: "DeepSeek API", icon: "key.horizontal") {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        fieldLabel("API Key")
                        Spacer()
                        HStack(spacing: 5) {
                            Circle()
                                .fill(model.hasAPIKey ? SATheme.success : SATheme.warning)
                                .frame(width: 5.5, height: 5.5)
                            Text(model.hasAPIKey ? "已配置" : "未配置")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(model.hasAPIKey ? SATheme.success : SATheme.warning)
                        }
                    }
                    HStack(spacing: 8) {
                        Group {
                            if local.revealKey {
                                TextField("sk-...", text: $model.apiKey)
                            } else {
                                SecureField("sk-...", text: $model.apiKey)
                            }
                        }
                        .darkField()
                        .onSubmit { model.saveAPIKeyNow() }
                        Button {
                            pasteAPIKey()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.on.clipboard")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text("粘贴")
                                    .font(.system(size: 11.5, weight: .semibold))
                            }
                        }
                        .buttonStyle(SecondaryButtonStyle(horizontal: 10, vertical: 8, fontSize: 11.5, tint: model.accentTheme.color))
                        .help("从剪贴板粘贴 API Key")
                        HoverIconButton(systemName: local.revealKey ? "eye.slash" : "eye", help: local.revealKey ? "隐藏 API Key" : "显示 API Key", size: 30) {
                            local.revealKey.toggle()
                        }
                    }
                    if let hint = local.pasteHint {
                        Label(hint, systemImage: "info.circle")
                            .font(.system(size: 11))
                            .foregroundStyle(SATheme.warning)
                    }
                    HStack(spacing: 10) {
                        Button {
                            openExternalURL("https://platform.deepseek.com/api_keys")
                        } label: {
                            HStack(spacing: 4) {
                                Text("获取 API Key")
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 9, weight: .semibold))
                            }
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(model.accentTheme.color)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Text("仅保存在本机应用目录，当前用户可读")
                            .font(.system(size: 10.5))
                            .foregroundStyle(SATheme.textTertiary)
                    }
                    if let notice = model.credentialNotice {
                        Label(notice, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(SATheme.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Rectangle()
                    .fill(Color.white.opacity(0.06))
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 7) {
                    fieldLabel("API 地址")
                    TextField("https://api.deepseek.com", text: $model.baseURL)
                        .darkField()
                    SettingHint(text: "默认 https://api.deepseek.com。也支持兼容 Chat Completions 的地址（本机调试可使用 http://127.0.0.1）。")
                }

                VStack(alignment: .leading, spacing: 7) {
                    fieldLabel("模型")
                    TextField("deepseek-flash", text: $model.model)
                        .darkField()
                    SettingHint(text: "deepseek-flash 支持图像输入与思考模式；deepseek-v4-pro 仅支持文本，需要关闭「发送截图」使用本地 OCR。")
                }

                HStack {
                    Spacer()
                    Button("恢复默认地址与模型") {
                        model.baseURL = AppModel.defaultBaseURL
                        model.model = AppModel.defaultModel
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(SATheme.textTertiary)
                }
            }

            SettingsCard(title: "图像识别方式", icon: "photo.on.rectangle.angled") {
                Toggle(isOn: $model.sendImages) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("发送截图给 DeepSeek 视觉模型")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(SATheme.text)
                        Text("把识别框内的画面直接作为图片输入，公式、图表、手写内容都能理解。关闭后只发送本地 OCR 文字，适合纯文本模型。")
                            .font(.system(size: 11.5))
                            .foregroundStyle(SATheme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.switch)
                .tint(model.accentTheme.color)
            }

            SettingsCard(title: "连接检查", icon: "antenna.radiowaves.left.and.right") {
                HStack(spacing: 10) {
                    Button {
                        Task { await model.testConnection() }
                    } label: {
                        HStack(spacing: 6) {
                            if model.isTestingConnection {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "bolt.horizontal.circle")
                            }
                            Text(model.isTestingConnection ? "正在测试…" : "测试连接")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle(color: model.accentTheme.color, horizontal: 14, vertical: 7, fontSize: 12.5))
                    .disabled(!model.hasAPIKey || model.isTestingConnection)

                    if let result = model.connectionTestResult {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: result.success ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(result.success ? SATheme.success : SATheme.danger)
                                .padding(.top, 1)
                            Text(result.message)
                                .font(.system(size: 11.5))
                                .foregroundStyle(result.success ? SATheme.textSecondary : SATheme.danger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                }
                SettingHint(text: "测试只发送一小段文字来验证 Key、地址与模型名，不会发送截图。")
            }

            SettingsCard(title: "隐私与数据", icon: "lock.shield") {
                VStack(alignment: .leading, spacing: 8) {
                    trustRow(icon: "key.fill", text: "API Key 只保存在本机应用目录（仅当前用户可读），不写入日志。")
                    trustRow(icon: "viewfinder", text: "只有点击「解答」或开启自动识别时，才截取识别框内的画面。")
                    trustRow(icon: "icloud.and.arrow.up", text: "截图与题目会发送到上面填写的 API 地址；本地 OCR 使用 macOS 内置 Vision 框架，不联网。")
                    trustRow(icon: "internaldrive", text: "历史记录与截图保存在本机的 Application Support/ScreenAnswer，可随时在「通用」中清空。")
                }
            }
        }
    }

    private func pasteAPIKey() {
        guard let raw = NSPasteboard.general.string(forType: .string) else {
            local.pasteHint = "剪贴板里没有文本。请先复制 API Key，再点「粘贴」。"
            return
        }
        let key = raw.components(separatedBy: .whitespacesAndNewlines).joined()
        guard !key.isEmpty else {
            local.pasteHint = "剪贴板里没有文本。请先复制 API Key，再点「粘贴」。"
            return
        }
        local.pasteHint = nil
        model.apiKey = key
        model.saveAPIKeyNow(key)
    }

    private func trustRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(model.accentTheme.color)
                .frame(width: 16)
                .padding(.top, 1.5)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(SATheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(2)
        }
    }
}

// MARK: - 解答设置

struct AnswerSettingsTab: View {
    @ObservedObject var model: AppModel

    private let tokensOptions = [1024, 2048, 4096, 8192, 16384]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsPageHeader(title: "解答设置", subtitle: "选择回答风格、思考强度与提示词")

            SettingsCard(title: "回答模式", subtitle: "点击切换", icon: "sparkles") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(AnswerMode.allCases) { mode in
                        ModeCard(
                            mode: mode,
                            selected: model.answerMode == mode,
                            accent: model.accentTheme.color
                        ) {
                            model.answerMode = mode
                        }
                    }
                }
                if model.answerMode == .custom {
                    VStack(alignment: .leading, spacing: 7) {
                        fieldLabel("自定义指令")
                        DarkTextEditor(text: $model.customPrompt, minHeight: 76)
                        SettingHint(text: "这段文字会替代上面的预设指令。留空时使用默认自定义指令。")
                    }
                    .padding(.top, 2)
                }
            }

            SettingsCard(title: "思考强度", icon: "brain.head.profile") {
                HStack(spacing: 8) {
                    ForEach(ThinkingLevel.allCases) { level in
                        PillButton(
                            title: level == .off ? "极速" : "思考·" + level.shortTitle,
                            selected: model.thinking == level,
                            accent: model.accentTheme.color
                        ) {
                            model.thinking = level
                        }
                    }
                    Spacer(minLength: 0)
                }
                SettingHint(text: "\(model.thinking.title)：\(model.thinking.detail)。思考过程会在答案面板中折叠显示，不会混入正文。")
            }

            SettingsCard(title: "最大输出长度", icon: "text.append") {
                HStack(spacing: 8) {
                    ForEach(tokensOptions, id: \.self) { value in
                        PillButton(
                            title: tokenLabel(value),
                            selected: model.maxTokens == value,
                            accent: model.accentTheme.color
                        ) {
                            model.maxTokens = value
                        }
                    }
                    Spacer(minLength: 0)
                }
                SettingHint(text: "单次回答允许生成的最大 Token 数。题目较长或需要详细解析时，可以调到 8K 或 16K。")
            }

            SettingsCard(title: "系统提示词", subtitle: "对所有模式生效", icon: "terminal") {
                DarkTextEditor(text: $model.systemPrompt, minHeight: 94)
                HStack {
                    SettingHint(text: "定义助手的身份与作答原则。修改后对下一次解答或追问生效。")
                    Spacer(minLength: 10)
                    Button("恢复默认") {
                        model.systemPrompt = AppModel.defaultSystemPrompt
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(model.accentTheme.color)
                }
            }
        }
    }

    private func tokenLabel(_ value: Int) -> String {
        if value >= 1024 { return "\(value / 1024)K" }
        return "\(value)"
    }
}

struct ModeCard: View {
    let mode: AnswerMode
    let selected: Bool
    let accent: Color
    let action: () -> Void
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(selected ? accent.opacity(0.22) : Color.white.opacity(0.055))
                        .frame(width: 30, height: 30)
                    Image(systemName: mode.icon)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(selected ? accent : SATheme.textSecondary)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(mode.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(selected ? SATheme.text : SATheme.text.opacity(0.9))
                    Text(mode.subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(SATheme.textTertiary)
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accent)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(selected ? accent.opacity(0.09) : Color.white.opacity(hover.isHovering ? 0.055 : 0.025))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(selected ? accent.opacity(0.55) : Color.white.opacity(0.065), lineWidth: selected ? 1.2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovering = $0 }
    }
}

// MARK: - 识别框设置

struct FrameSettingsTab: View {
    @ObservedObject var model: AppModel

    private var accent: Color { model.accentTheme.color }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsPageHeader(title: "识别框", subtitle: "外观、位置大小、自动识别与快捷键")

            SettingsCard(title: "外观", icon: "paintpalette") {
                HStack(alignment: .center, spacing: 16) {
                    FramePreview(color: accent, lineWidth: CGFloat(model.borderWidth) * 0.95)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 5) {
                            ForEach(AccentTheme.allCases) { theme in
                                Button {
                                    model.accentTheme = theme
                                } label: {
                                    ZStack {
                                        Circle()
                                            .fill(
                                                LinearGradient(
                                                    colors: [theme.color, theme.secondaryColor],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                            )
                                            .frame(width: 24, height: 24)
                                        Circle()
                                            .strokeBorder(Color.white.opacity(model.accentTheme == theme ? 0.95 : 0.16), lineWidth: model.accentTheme == theme ? 2.4 : 1)
                                            .frame(width: 30, height: 30)
                                    }
                                    .frame(width: 34, height: 34)
                                    .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .help(theme.name)
                            }
                        }
                        HStack(spacing: 10) {
                            Text("线条粗细")
                                .font(.system(size: 11.5))
                                .foregroundStyle(SATheme.textSecondary)
                            Slider(value: $model.borderWidth, in: 2...6, step: 1)
                                .tint(accent)
                                .frame(width: 170)
                            Text("\(Int(model.borderWidth)) px")
                                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(SATheme.text)
                                .frame(width: 34, alignment: .leading)
                        }
                    }
                    Spacer(minLength: 0)
                }
                SettingHint(text: "拖动任意一条边或四个角可以调整大小；按住工具栏最左侧的三横线手柄可以移动整个识别框。设置会即时生效并自动记住。")
            }

            SettingsCard(title: "位置与大小", icon: "arrow.up.left.and.arrow.down.right") {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("当前区域：\(Int(model.region.width)) × \(Int(model.region.height)) 点")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(SATheme.text)
                        Text("位置：(\(Int(model.region.minX)), \(Int(model.region.minY))) · 最小 \(Int(FrameGeometry.minSize.width)) × \(Int(FrameGeometry.minSize.height))")
                            .font(.system(size: 11))
                            .foregroundStyle(SATheme.textTertiary)
                    }
                    Spacer(minLength: 8)
                    Button("重置位置与大小") {
                        model.resetRegion()
                    }
                    .buttonStyle(SecondaryButtonStyle(horizontal: 12, vertical: 7, fontSize: 12))
                }
                Toggle(isOn: Binding(get: { model.frameVisible }, set: { model.setFrameVisible($0) })) {
                    Text("显示识别框")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(SATheme.text)
                }
                .toggleStyle(.switch)
                .tint(accent)
            }

            SettingsCard(title: "自动识别", subtitle: "画面变化时自动解答", icon: "eye") {
                Toggle(isOn: Binding(get: { model.autoWatch }, set: { model.setAutoWatch($0) })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("自动识别框内内容变化")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(SATheme.text)
                        Text("每隔一段时间截取识别框并与上一帧比较，内容明显变化时自动重新解答。正在生成时不会重复触发。")
                            .font(.system(size: 11.5))
                            .foregroundStyle(SATheme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.switch)
                .tint(accent)

                HStack(spacing: 7) {
                    Text("检查间隔")
                        .font(.system(size: 11.5))
                        .foregroundStyle(SATheme.textSecondary)
                        .frame(width: 58, alignment: .leading)
                    ForEach(AppModel.allowedIntervals, id: \.self) { value in
                        PillButton(
                            title: value == value.rounded() ? "\(Int(value))s" : String(format: "%.1fs", value),
                            selected: model.autoInterval == value,
                            accent: accent
                        ) {
                            model.autoInterval = value
                        }
                    }
                    Spacer(minLength: 0)
                }

                HStack(spacing: 7) {
                    Text("变化灵敏度")
                        .font(.system(size: 11.5))
                        .foregroundStyle(SATheme.textSecondary)
                        .frame(width: 70, alignment: .leading)
                    ForEach(ChangeSensitivity.allCases) { level in
                        PillButton(title: level.title, selected: model.autoSensitivity == level, accent: accent) {
                            model.autoSensitivity = level
                        }
                    }
                    Spacer(minLength: 0)
                }
                SettingHint(text: "灵敏：较小的画面变化也会触发；保守：只在明显换题或翻页时触发。自动识别期间隐藏识别框会自动关闭该功能。")
            }

            SettingsCard(title: "全局快捷键", icon: "command") {
                VStack(alignment: .leading, spacing: 8) {
                    ShortcutRow(keys: "⌥⌘R", title: "识别并解答；生成过程中按下可停止生成")
                    ShortcutRow(keys: "⌥⌘B", title: "显示或隐藏识别框")
                }
                SettingHint(text: "在任何应用中都可以使用。也可以点击菜单栏图标进行相同操作。")
            }
        }
    }
}

// MARK: - 通用设置

final class GeneralLocalState: ObservableObject {
    @Published var confirmClearHistory = false
}

struct GeneralSettingsTab: View {
    @ObservedObject var model: AppModel
    @StateObject private var local = GeneralLocalState()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsPageHeader(title: "通用", subtitle: "启动与常驻、面板、本地数据")

            SettingsCard(title: "启动与常驻", icon: "power") {
                Toggle(isOn: Binding(get: { model.loginItemEnabled }, set: { model.setLoginItem($0) })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("登录时自动启动")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(SATheme.text)
                        Text("开机登录后自动运行在菜单栏，识别框与全局快捷键随时可用。")
                            .font(.system(size: 11.5))
                            .foregroundStyle(SATheme.textTertiary)
                    }
                }
                .toggleStyle(.switch)
                .tint(model.accentTheme.color)
                .disabled(model.isUpdatingLoginItem)

                HStack(spacing: 8) {
                    Text("当前状态：\(LoginItemManager.statusDescription)")
                        .font(.system(size: 11))
                        .foregroundStyle(SATheme.textTertiary)
                    Spacer(minLength: 6)
                    Button("打开登录项设置") {
                        LoginItemManager.openLoginItemsSettings()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(model.accentTheme.color)
                }
                if let notice = model.loginItemNotice {
                    Label(notice, systemImage: "info.circle")
                        .font(.system(size: 11))
                        .foregroundStyle(SATheme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                SettingHint(text: "如果系统要求确认，可在 系统设置 › 通用 › 登录项 中允许「识屏答题」。")
            }

            SettingsCard(title: "面板与引导", icon: "rectangle.on.rectangle") {
                HStack(spacing: 8) {
                    Button("显示答案面板") {
                        NotificationCenter.default.post(name: .saShowAnswerPanel, object: nil)
                    }
                    .buttonStyle(SecondaryButtonStyle(horizontal: 12, vertical: 7, fontSize: 12))
                    Button("打开使用向导") {
                        NotificationCenter.default.post(name: .saOpenWelcome, object: nil)
                    }
                    .buttonStyle(SecondaryButtonStyle(horizontal: 12, vertical: 7, fontSize: 12))
                    Button("显示识别框") {
                        model.setFrameVisible(true)
                    }
                    .buttonStyle(SecondaryButtonStyle(horizontal: 12, vertical: 7, fontSize: 12))
                    Spacer(minLength: 0)
                }
            }

            SettingsCard(title: "本地数据", icon: "internaldrive") {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("历史记录：\(model.history.count) 条")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(SATheme.text)
                        Text("保存在本机 Application Support/ScreenAnswer，最多保留最近 \(AppModel.maxHistoryCount) 次会话。")
                            .font(.system(size: 11))
                            .foregroundStyle(SATheme.textTertiary)
                    }
                    Spacer(minLength: 8)
                    Button("打开数据文件夹") {
                        model.revealHistoryFolder()
                    }
                    .buttonStyle(SecondaryButtonStyle(horizontal: 12, vertical: 7, fontSize: 12))
                    Button("清空历史") {
                        local.confirmClearHistory = true
                    }
                    .buttonStyle(SecondaryButtonStyle(horizontal: 12, vertical: 7, fontSize: 12, tint: SATheme.danger))
                    .disabled(model.history.isEmpty)
                }
                SettingHint(text: "清空历史会同时删除保存的截图文件；不影响 API Key 和你的设置。")
            }

            SettingsCard(title: "小提示", icon: "lightbulb") {
                VStack(alignment: .leading, spacing: 7) {
                    tipRow("math", "识别框可以放在题目上方，答案面板会自动避开识别框，不会挡住题目。")
                    tipRow("macwindow", "识别框和答案面板都浮在其他应用上方，切换题目时无需切换窗口。")
                    tipRow("checkmark.seal", "AI 生成的答案可能存在错误，关键结论请自行核对。")
                }
            }
        }
        .alert("清空全部历史记录？", isPresented: $local.confirmClearHistory) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) { model.clearHistory() }
        } message: {
            Text("这会删除所有已保存的截图与回答，且无法恢复。")
        }
    }

    private func tipRow(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(model.accentTheme.color)
                .frame(width: 16)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(SATheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(2)
        }
    }
}

// MARK: - 关于

struct AboutSettingsTab: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsPageHeader(title: "关于", subtitle: "识屏答题 · 为这台 Mac 打造的框选式 AI 解题助手")

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 14) {
                    BrandMark(size: 58, theme: model.accentTheme)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("识屏答题")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(SATheme.text)
                        Text("版本 1.0.0 · macOS 14.0 及以上 · 原生 Swift 应用")
                            .font(.system(size: 11.5))
                            .foregroundStyle(SATheme.textSecondary)
                        Text("把屏幕上的题目框进来，交给 DeepSeek 视觉模型读图、思考并解答。")
                            .font(.system(size: 12))
                            .foregroundStyle(SATheme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [model.accentTheme.color.opacity(0.16), Color(hex: "#111B2E").opacity(0.85)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(model.accentTheme.color.opacity(0.22), lineWidth: 1)
            )

            SettingsCard(title: "核心能力", icon: "sparkles") {
                featureRow(icon: "viewfinder", title: "独立的可调识别框", text: "8 个边角手柄 + 工具栏移动手柄，位置、大小、颜色、线条粗细全部可调并自动记忆。")
                featureRow(icon: "eye", title: "DeepSeek 视觉识别", text: "直接发送框内截图给 deepseek-flash，支持公式、表格、图表和手写内容；也可切换为本地 OCR 文字模式。")
                featureRow(icon: "brain.head.profile", title: "流式思考与回答", text: "SSE 流式输出，思考过程与答案分离显示，支持停止生成、继续追问、复制和 Markdown/LaTeX 渲染。")
                featureRow(icon: "clock.arrow.circlepath", title: "历史记录与自动识别", text: "最近 40 次会话带截图保存；可定时检查框内内容变化并自动解答。")
            }

            SettingsCard(title: "隐私说明", icon: "lock.shield") {
                SettingHint(text: "识别框截图只会在你主动点击「解答」或开启自动识别时读取；截图和文字会发送到设置中填写的 API 地址（默认 DeepSeek）。API Key 只保存在本机应用目录（仅当前用户可读），不会写入日志或历史文件。历史记录与截图保存在本机，可在「通用」中清空。", icon: "hand.raised")
            }

            SettingsCard(title: "使用提醒", icon: "exclamationmark.triangle") {
                SettingHint(text: "本应用是学习与效率辅助工具。AI 生成的答案、公式和翻译可能存在错误或遗漏，请自行核对后再使用。", icon: "checkmark.seal")
            }

            HStack(spacing: 14) {
                Button("DeepSeek 开放平台") {
                    openExternalURL("https://platform.deepseek.com/")
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(model.accentTheme.color)
                Button("API 文档") {
                    openExternalURL("https://api-docs.deepseek.com/")
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(model.accentTheme.color)
                Spacer()
            }
            .padding(.horizontal, 2)
        }
    }

    private func featureRow(icon: String, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(model.accentTheme.color.opacity(0.13))
                    .frame(width: 26, height: 26)
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(model.accentTheme.color)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(SATheme.text)
                Text(text)
                    .font(.system(size: 11.5))
                    .foregroundStyle(SATheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)
            }
        }
    }
}
