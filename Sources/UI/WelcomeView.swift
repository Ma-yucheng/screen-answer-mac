import SwiftUI
import AppKit
import Combine

final class WelcomeUIState: ObservableObject {
    @Published var permissionGranted: Bool = false
    @Published var requestAttempted: Bool = false
}

struct WelcomeView: View {
    @ObservedObject var model: AppModel
    let onOpenSettings: () -> Void
    let onFinish: () -> Void

    @StateObject private var ui = WelcomeUIState()
    private let ticker = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            steps
            statusCard
            footer
        }
        .padding(.horizontal, 30)
        .padding(.top, 26)
        .padding(.bottom, 22)
        .frame(width: 720, height: 600, alignment: .top)
        .background(AppBackground())
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .onAppear { refreshPermission() }
        .onReceive(ticker) { _ in refreshPermission() }
    }

    private var accent: Color { model.accentTheme.color }

    private func refreshPermission() {
        let granted = PermissionService.screenRecordingGranted
        if ui.permissionGranted != granted {
            ui.permissionGranted = granted
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            BrandMark(size: 66, theme: model.accentTheme)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text("欢迎使用识屏答题")
                        .font(.system(size: 25, weight: .bold, design: .rounded))
                        .foregroundStyle(SATheme.text)
                }
                Text("框住屏幕上的内容，让 DeepSeek 帮你读图、思考、解答。")
                    .font(.system(size: 13))
                    .foregroundStyle(SATheme.textSecondary)
            }
            Spacer(minLength: 0)
        }
    }

    private var steps: some View {
        HStack(spacing: 12) {
            WelcomeStepCard(
                number: "1",
                icon: "viewfinder",
                title: "框选内容",
                text: "移动或缩放识别框，圈住题目、图表或任意文字。",
                accent: accent
            )
            WelcomeStepCard(
                number: "2",
                icon: "checkmark.shield",
                title: "授权并连接",
                text: "允许屏幕录制，填入 DeepSeek API Key。",
                accent: accent
            )
            WelcomeStepCard(
                number: "3",
                icon: "sparkles",
                title: "解答与追问",
                text: "按 ⌥⌘R 或点击「解答」，答案面板会给出解析。",
                accent: accent
            )
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "checklist")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(accent)
                Text("开始前的两项准备")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(SATheme.text)
                Spacer()
                Text(readyForUse ? "全部就绪" : "还差 \(missingCount) 项")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(readyForUse ? SATheme.success : SATheme.warning)
            }
            .padding(.bottom, 12)

            permissionRow
            Rectangle()
                .fill(Color.white.opacity(0.065))
                .frame(height: 1)
                .padding(.vertical, 12)
            apiKeyRow

            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(SATheme.card.opacity(0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(SATheme.stroke, lineWidth: 1)
        )
    }

    private var permissionRow: some View {
        HStack(alignment: .top, spacing: 11) {
            statusIcon(system: "rectangle.inset.filled.and.person.filled", granted: ui.permissionGranted)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text("屏幕录制权限")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(SATheme.text)
                    statusBadge(granted: ui.permissionGranted, grantedText: "已授权", missingText: "未授权")
                }
                Text(ui.permissionGranted
                     ? "已允许。应用只截取识别框内的画面，并排除自己的浮窗。"
                     : "请在 系统设置 › 隐私与安全性 › 录屏与系统录音 中打开「识屏答题」的开关。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(SATheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if ui.requestAttempted && !ui.permissionGranted {
                    Text("已发起授权请求。若系统设置列表里没有「识屏答题」，请点列表下方的「+」手动选择桌面上的「识屏答题」；若开关打开后又弹回，请先用「−」删除旧条目，再重新添加并开启。授权后这里会自动变为「已授权」。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(SATheme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if !ui.permissionGranted {
                    Text("授权后如果状态没有立刻更新，请重新打开一次应用。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(SATheme.textTertiary)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                if !ui.permissionGranted {
                    Button("授权屏幕录制") { requestPermission() }
                        .buttonStyle(PrimaryButtonStyle(color: accent, horizontal: 12, vertical: 6, fontSize: 11.5))
                    Button("打开系统设置") { PermissionService.openScreenRecordingSettings() }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(accent)
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(SATheme.success)
                        .padding(.top, 3)
                }
            }
        }
    }

    private var apiKeyRow: some View {
        HStack(alignment: .top, spacing: 11) {
            statusIcon(system: "key.horizontal.fill", granted: model.hasAPIKey)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text("DeepSeek API Key")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(SATheme.text)
                    statusBadge(granted: model.hasAPIKey, grantedText: "已配置", missingText: "未配置")
                }
                Text(model.hasAPIKey
                     ? "已保存在本机应用数据目录（仅当前用户可读），仅用于从本机向 \(hostLabel) 发起请求。"
                     : "在 DeepSeek 开放平台创建 API Key，然后填入本应用的设置。Key 只保存在本机应用数据目录。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(SATheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if model.hasAPIKey {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(SATheme.success)
                    .padding(.top, 3)
            } else {
                Button("去填写") { onOpenSettings() }
                    .buttonStyle(PrimaryButtonStyle(color: accent, horizontal: 14, vertical: 6, fontSize: 11.5))
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Label("API Key 只保存在本机应用目录", systemImage: "lock.fill")
                .font(.system(size: 10.5))
                .foregroundStyle(SATheme.textTertiary)
            Spacer(minLength: 8)
            Button("稍后再说") { onFinish() }
                .buttonStyle(SecondaryButtonStyle(horizontal: 13, vertical: 8, fontSize: 12.5))
            Button(primaryTitle) { primaryAction() }
                .buttonStyle(PrimaryButtonStyle(color: accent, horizontal: 18, vertical: 8, fontSize: 12.5))
        }
    }

    private var readyForUse: Bool {
        ui.permissionGranted && model.hasAPIKey
    }

    private var missingCount: Int {
        (ui.permissionGranted ? 0 : 1) + (model.hasAPIKey ? 0 : 1)
    }

    private var primaryTitle: String {
        if !ui.permissionGranted { return "授权屏幕录制" }
        if !model.hasAPIKey { return "填写 API Key" }
        return "开始使用"
    }

    private func primaryAction() {
        if !ui.permissionGranted {
            requestPermission()
        } else if !model.hasAPIKey {
            onOpenSettings()
        } else {
            onFinish()
        }
    }

    private func requestPermission() {
        ui.requestAttempted = true
        Task { @MainActor in
            _ = await PermissionService.requestScreenRecording()
            let granted = PermissionService.screenRecordingGranted
            if ui.permissionGranted != granted { ui.permissionGranted = granted }
            // 若系统没有自动打开设置，帮用户直接进入正确的权限面板。
            if !granted {
                PermissionService.openScreenRecordingSettings()
            }
        }
    }

    private var hostLabel: String {
        URL(string: model.baseURL)?.host ?? model.baseURL
    }

    private func statusIcon(system: String, granted: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill((granted ? SATheme.success : SATheme.warning).opacity(0.13))
                .frame(width: 34, height: 34)
            Image(systemName: system)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(granted ? SATheme.success : SATheme.warning)
        }
    }

    private func statusBadge(granted: Bool, grantedText: String, missingText: String) -> some View {
        Text(granted ? grantedText : missingText)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(granted ? SATheme.success : SATheme.warning)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill((granted ? SATheme.success : SATheme.warning).opacity(0.12))
            )
    }
}

struct WelcomeStepCard: View {
    let number: String
    let icon: String
    let title: String
    let text: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [accent.opacity(0.24), accent.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 34, height: 34)
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(accent)
                }
                Spacer()
                Text(number)
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.075))
            }
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(SATheme.text)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(SATheme.textSecondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 126, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(SATheme.card.opacity(0.7))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(SATheme.stroke, lineWidth: 1)
        )
    }
}
