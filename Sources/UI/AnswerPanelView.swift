import SwiftUI
import AppKit

final class AnswerPanelUIState: ObservableObject {
    @Published var followUpText: String = ""
    @Published var didCopy: Bool = false
    @Published var ocrExpanded: Bool = false
    @Published var reasoningExpanded: Bool = false
}

struct AnswerPanelView: View {
    @ObservedObject var model: AppModel

    @StateObject private var ui = AnswerPanelUIState()
    @FocusState private var followUpFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            divider
            content
            divider
            footer
        }
        .background(
            PanelBackdrop(accent: model.accentTheme)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.075))
            .frame(height: 1)
    }

    // MARK: 顶部栏

    private var header: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .leading) {
                WindowDragArea()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                HStack(spacing: 9) {
                    BrandMark(size: 27, theme: model.accentTheme)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("识屏解答")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(SATheme.text)
                        HStack(spacing: 5) {
                            Circle()
                                .fill(statusColor)
                                .frame(width: 5.5, height: 5.5)
                            Text(statusText)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(SATheme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 1) {
                HoverIconButton(
                    systemName: ui.didCopy ? "checkmark" : "doc.on.doc",
                    help: "复制全部回答",
                    tint: model.lastAnswerText.isEmpty ? SATheme.textTertiary.opacity(0.5) : SATheme.textSecondary,
                    active: ui.didCopy,
                    activeColor: SATheme.success,
                    action: copyAnswer
                )
                .disabled(model.lastAnswerText.isEmpty)

                HoverIconButton(systemName: "clock.arrow.circlepath", help: "历史记录", action: {
                    NotificationCenter.default.post(name: .saOpenHistory, object: nil)
                })

                HoverIconButton(systemName: "gearshape", help: "设置", action: {
                    NotificationCenter.default.post(name: .saOpenSettings, object: nil)
                })

                HoverIconButton(
                    systemName: model.answerPanelExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                    help: model.answerPanelExpanded ? "还原面板大小" : "放大面板",
                    action: {
                        model.answerPanelExpanded.toggle()
                    }
                )

                HoverIconButton(systemName: "xmark", help: "隐藏答案面板（识别框仍会保留）", action: {
                    NotificationCenter.default.post(name: .saHideAnswerPanel, object: nil)
                })
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(height: 54)
    }

    private var statusColor: Color {
        if model.phase.isBusy { return model.accentTheme.color }
        switch model.phase {
        case .failed: return SATheme.danger
        case .stopped: return SATheme.warning
        case .done: return SATheme.success
        default:
            if !model.hasAPIKey { return SATheme.warning }
            return SATheme.textTertiary
        }
    }

    private var statusText: String {
        if model.phase.isBusy {
            return model.phase.title + "…"
        }
        switch model.phase {
        case .failed:
            return "未完成"
        case .stopped:
            return "已停止生成"
        case .done:
            if model.viewingHistory { return "历史记录 · 可继续追问" }
            if let latency = model.lastLatency {
                return String(format: "已完成 · %.1f 秒", latency)
            }
            return "已完成"
        default:
            return model.hasAPIKey ? "就绪" : "未配置 API Key"
        }
    }

    // MARK: 主体

    @ViewBuilder
    private var content: some View {
        VStack(spacing: 0) {
            if !trimmedOCR.isEmpty {
                ocrStrip
            }
            let reasoning = currentReasoning
            if !reasoning.isEmpty {
                reasoningStrip(reasoning)
            }
            if let failure = model.failure {
                ErrorCard(failure: failure, model: model)
            } else {
                AnswerWebView(payload: renderPayload)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.clear)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var trimmedOCR: String {
        model.ocrText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var currentReasoning: String {
        let text = model.turns.last?.reasoning ?? ""
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var renderPayload: AnswerRenderPayload {
        let turns = model.turns.map { RenderTurn(question: $0.userText, answer: $0.answer) }
        let placeholder: RenderPlaceholder
        switch model.phase {
        case .capturing:
            placeholder = RenderPlaceholder(kind: "capturing", title: "正在截取屏幕", subtitle: "只读取识别框内的画面，不会截取其他区域")
        case .recognizing:
            placeholder = RenderPlaceholder(kind: "recognizing", title: "正在识别框内文字", subtitle: "正在用本机 OCR 读取内容")
        case .thinking:
            placeholder = RenderPlaceholder(kind: "thinking", title: "正在深度思考", subtitle: "DeepSeek 正在分析框选内容，请稍候")
        case .answering:
            placeholder = RenderPlaceholder(kind: "answering", title: "正在作答")
        case .stopped:
            placeholder = RenderPlaceholder(kind: "stopped", title: "已停止生成", subtitle: "可以重新解答，或在已有回答的基础上继续追问")
        case .idle, .done, .failed:
            placeholder = .welcome
        }
        let streaming = model.phase.isBusy
        return AnswerRenderPayload(
            turns: turns,
            placeholder: placeholder,
            accentHex: model.accentTheme.hex,
            accent2Hex: model.accentTheme.secondaryHex,
            streaming: streaming,
            scrollTop: model.viewingHistory && !streaming
        )
    }

    // MARK: OCR 卡片

    private var ocrStrip: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.16)) { ui.ocrExpanded.toggle() }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "text.viewfinder")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(model.accentTheme.color)
                    Text("识别到的文字")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(SATheme.textSecondary)
                    Text("本地 OCR · 仅供参考")
                        .font(.system(size: 10.5))
                        .foregroundStyle(SATheme.textTertiary)
                    Spacer(minLength: 0)
                    Image(systemName: ui.ocrExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(SATheme.textTertiary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if ui.ocrExpanded {
                ScrollView(.vertical, showsIndicators: false) {
                    Text(trimmedOCR)
                        .font(.system(size: 11.5))
                        .foregroundStyle(SATheme.textSecondary)
                        .lineSpacing(3)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)
                }
                .frame(maxHeight: 96)
            }
        }
        .background(Color.white.opacity(0.026))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1)
        }
    }

    // MARK: 思考过程卡片

    private func reasoningStrip(_ text: String) -> some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.16)) { ui.reasoningExpanded.toggle() }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "brain.head.profile")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(model.accentTheme.color)
                    Text("深度思考")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(SATheme.textSecondary)
                    if model.phase == .thinking || model.phase == .recognizing {
                        Text("思考中…")
                            .font(.system(size: 10.5))
                            .foregroundStyle(model.accentTheme.color)
                    } else {
                        Text("\(text.count) 字")
                            .font(.system(size: 10.5))
                            .foregroundStyle(SATheme.textTertiary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: ui.reasoningExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(SATheme.textTertiary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if ui.reasoningExpanded {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        Text(text)
                            .font(.system(size: 11.5))
                            .foregroundStyle(SATheme.textSecondary)
                            .lineSpacing(3.2)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 8)
                        Color.clear.frame(height: 1).id("reasoning-bottom")
                    }
                    .frame(maxHeight: 132)
                    .onChange(of: text) { _, _ in
                        if model.phase == .thinking {
                            proxy.scrollTo("reasoning-bottom", anchor: .bottom)
                        }
                    }
                }
            }
        }
        .background(Color.white.opacity(0.026))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1)
        }
    }

    // MARK: 底部追问栏

    private var footer: some View {
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "text.bubble")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(SATheme.textTertiary)
                    TextField(followUpPlaceholder, text: $ui.followUpText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundStyle(SATheme.text)
                        .focused($followUpFocused)
                        .disabled(!model.followUpFieldEnabled)
                        .onSubmit { submitFollowUp() }
                    if !ui.followUpText.isEmpty {
                        Button {
                            ui.followUpText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(SATheme.textTertiary)
                        }
                        .buttonStyle(.plain)
                        .help("清空输入")
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.black.opacity(0.27))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.085), lineWidth: 1)
                )

                if model.phase.isBusy {
                    Button(action: { model.stopGeneration() }) {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color(hex: "#1A0C0C"))
                            .frame(width: 34, height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(Color(hex: "#FF8A8A"))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("停止生成")
                } else {
                    Button(action: submitFollowUp) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(Color(hex: "#061018"))
                            .frame(width: 34, height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(
                                        canSubmitFollowUp
                                            ? AnyShapeStyle(LinearGradient(colors: [model.accentTheme.color, model.accentTheme.secondaryColor], startPoint: .topLeading, endPoint: .bottomTrailing))
                                            : AnyShapeStyle(Color.white.opacity(0.09))
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSubmitFollowUp)
                    .help("发送追问（Enter）")
                }
            }

            HStack(spacing: 4) {
                if model.phase.isBusy {
                    Text("生成过程中可随时点击右侧按钮停止")
                } else if canSubmitFollowUp {
                    Text("Enter 发送追问")
                } else if model.followUpFieldEnabled {
                    Text("输入问题后按 Enter 发送")
                } else {
                    Text("完成一次解答后，可以在这里继续追问")
                }
                Spacer(minLength: 6)
                Text("⌥⌘R 重新截取解答")
            }
            .font(.system(size: 10.5))
            .foregroundStyle(SATheme.textTertiary)
            .padding(.horizontal, 3)
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    private var followUpPlaceholder: String {
        if model.followUpFieldEnabled { return "继续追问，例如：为什么这一步成立？" }
        if model.phase.isBusy { return "正在解答，稍后可以继续追问" }
        return "解答后可以继续追问"
    }

    private var canSubmitFollowUp: Bool {
        model.canFollowUp && !ui.followUpText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func submitFollowUp() {
        let text = ui.followUpText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, model.canFollowUp else { return }
        ui.followUpText = ""
        model.sendFollowUp(text)
        DispatchQueue.main.async {
            followUpFocused = true
        }
    }

    private func copyAnswer() {
        let text = model.exportText
        guard !text.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        ui.didCopy = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            ui.didCopy = false
        }
    }
}

// MARK: - 错误卡片

struct ErrorCard: View {
    let failure: AnswerFailure
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(iconColor.opacity(0.14))
                    .frame(width: 54, height: 54)
                Image(systemName: iconName)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(iconColor)
            }
            VStack(spacing: 6) {
                Text(failure.title)
                    .font(.system(size: 15.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(SATheme.text)
                Text(failure.message)
                    .font(.system(size: 12.5))
                    .foregroundStyle(SATheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let detail = failure.detail, !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(SATheme.textTertiary)
                    .lineLimit(5)
                    .textSelection(.enabled)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.black.opacity(0.25))
                    )
            }
            HStack(spacing: 8) {
                ForEach(actions, id: \.title) { action in
                    if action.isPrimary {
                        Button(action.title) { action.handler() }
                            .buttonStyle(PrimaryButtonStyle(color: action.color, horizontal: 15, vertical: 8, fontSize: 12.5))
                    } else {
                        Button(action.title) { action.handler() }
                            .buttonStyle(SecondaryButtonStyle(horizontal: 15, vertical: 8, fontSize: 12.5))
                    }
                }
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 22)
        .frame(maxWidth: 392)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.075), lineWidth: 1)
        )
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var iconName: String {
        switch failure.kind {
        case .noAPIKey: return "key.horizontal"
        case .screenPermission: return "rectangle.dashed.badge.record"
        case .network: return "wifi.exclamationmark"
        case .auth: return "lock.trianglebadge.exclamationmark"
        case .balance: return "creditcard.trianglebadge.exclamationmark"
        case .rateLimit: return "hourglass"
        case .server: return "cloud.exclamationmark"
        case .config: return "gearshape.2"
        case .other: return "exclamationmark.triangle"
        }
    }

    private var iconColor: Color {
        switch failure.kind {
        case .rateLimit, .balance: return SATheme.warning
        default: return SATheme.danger
        }
    }

    private struct Action {
        let title: String
        let isPrimary: Bool
        let color: Color
        let handler: () -> Void
    }

    private var actions: [Action] {
        let accent = model.accentTheme.color
        switch failure.kind {
        case .noAPIKey:
            return [
                Action(title: "填写 API Key", isPrimary: true, color: accent) {
                    NotificationCenter.default.post(name: .saOpenSettings, object: nil)
                },
                Action(title: "重试", isPrimary: false, color: accent) {
                    model.retryLast()
                }
            ]
        case .screenPermission:
            return [
                Action(title: "打开系统设置", isPrimary: true, color: accent) {
                    PermissionService.openScreenRecordingSettings()
                },
                Action(title: "重新检测", isPrimary: false, color: accent) {
                    model.retryLast()
                }
            ]
        case .auth, .balance, .config:
            return [
                Action(title: "打开设置", isPrimary: true, color: accent) {
                    NotificationCenter.default.post(name: .saOpenSettings, object: nil)
                },
                Action(title: "重试", isPrimary: false, color: accent) {
                    model.retryLast()
                }
            ]
        default:
            return [
                Action(title: "重试", isPrimary: true, color: accent) {
                    model.retryLast()
                }
            ]
        }
    }
}
