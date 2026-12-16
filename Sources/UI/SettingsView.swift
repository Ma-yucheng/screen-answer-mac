import SwiftUI
import AppKit

enum SettingsTab: String, CaseIterable, Identifiable {
    case api
    case answer
    case frame
    case general
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .api: return "API 与模型"
        case .answer: return "解答设置"
        case .frame: return "识别框"
        case .general: return "通用"
        case .about: return "关于"
        }
    }

    var icon: String {
        switch self {
        case .api: return "key.horizontal"
        case .answer: return "text.bubble"
        case .frame: return "viewfinder"
        case .general: return "gearshape"
        case .about: return "sparkles"
        }
    }
}

final class SettingsUIState: ObservableObject {
    @Published var tab: SettingsTab = .api

    init() {
        // 供开发 / 截图测试直接定位某个标签页
        if let raw = ProcessInfo.processInfo.environment["SA_SETTINGS_TAB"], let tab = SettingsTab(rawValue: raw) {
            self.tab = tab
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @StateObject private var ui = SettingsUIState()

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle()
                .fill(Color.white.opacity(0.065))
                .frame(width: 1)
            ScrollView(.vertical, showsIndicators: false) {
                Group {
                    switch ui.tab {
                    case .api:
                        APISettingsTab(model: model)
                    case .answer:
                        AnswerSettingsTab(model: model)
                    case .frame:
                        FrameSettingsTab(model: model)
                    case .general:
                        GeneralSettingsTab(model: model)
                    case .about:
                        AboutSettingsTab(model: model)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 22)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 800, height: 640)
        .background(AppBackground())
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                BrandMark(size: 34, theme: model.accentTheme)
                VStack(alignment: .leading, spacing: 1) {
                    Text("识屏答题")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(SATheme.text)
                    Text("设置")
                        .font(.system(size: 11))
                        .foregroundStyle(SATheme.textTertiary)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 22)
            .padding(.bottom, 22)

            VStack(spacing: 4) {
                ForEach(SettingsTab.allCases) { tab in
                    SettingsTabButton(tab: tab, selected: ui.tab == tab, accent: model.accentTheme.color) {
                        ui.tab = tab
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 16)

            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(model.hasAPIKey ? SATheme.success : SATheme.warning)
                        .frame(width: 6, height: 6)
                    Text(model.hasAPIKey ? "API Key 已配置" : "API Key 未配置")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(SATheme.textSecondary)
                }
                Button {
                    NotificationCenter.default.post(name: .saOpenWelcome, object: nil)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("打开使用向导")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(model.accentTheme.color)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Text("v1.0.0 · 运行在本机")
                    .font(.system(size: 10.5))
                    .foregroundStyle(SATheme.textTertiary)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 18)
        }
        .frame(width: 186)
        .background(Color(hex: "#050A14").opacity(0.58))
    }
}

struct SettingsTabButton: View {
    let tab: SettingsTab
    let selected: Bool
    let accent: Color
    let action: () -> Void
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: tab.icon)
                    .font(.system(size: 12.5, weight: .semibold))
                    .frame(width: 18)
                    .foregroundStyle(selected ? accent : SATheme.textSecondary)
                Text(tab.title)
                    .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? SATheme.text : (hover.isHovering ? SATheme.text.opacity(0.92) : SATheme.textSecondary))
            .padding(.horizontal, 10)
            .frame(height: 35)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? Color.white.opacity(0.085) : (hover.isHovering ? Color.white.opacity(0.045) : Color.clear))
            )
            .overlay(alignment: .leading) {
                if selected {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(accent)
                        .frame(width: 2.5, height: 15)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovering = $0 }
    }
}

// MARK: - 通用小控件

struct PillButton: View {
    let title: String
    let selected: Bool
    let accent: Color
    let action: () -> Void
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? Color(hex: "#061018") : (hover.isHovering ? SATheme.text : SATheme.textSecondary))
                .padding(.horizontal, 11)
                .frame(height: 29)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            selected
                                ? AnyShapeStyle(LinearGradient(colors: [accent, accent.opacity(0.82)], startPoint: .top, endPoint: .bottom))
                                : AnyShapeStyle(Color.white.opacity(hover.isHovering ? 0.085 : 0.045))
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(selected ? Color.white.opacity(0.2) : Color.white.opacity(0.075), lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovering = $0 }
    }
}

struct KeyCap: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(SATheme.text)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.075))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
            )
    }
}

struct ShortcutRow: View {
    let keys: String
    let title: String

    var body: some View {
        HStack(spacing: 10) {
            KeyCap(text: keys)
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(SATheme.textSecondary)
            Spacer(minLength: 0)
        }
    }
}

struct FramePreview: View {
    let color: Color
    let lineWidth: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(0.25))
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let m: CGFloat = 12
                let arm: CGFloat = 12
                Path { p in
                    p.move(to: CGPoint(x: m, y: m + arm)); p.addLine(to: CGPoint(x: m, y: m)); p.addLine(to: CGPoint(x: m + arm, y: m))
                    p.move(to: CGPoint(x: w - m - arm, y: m)); p.addLine(to: CGPoint(x: w - m, y: m)); p.addLine(to: CGPoint(x: w - m, y: m + arm))
                    p.move(to: CGPoint(x: m, y: h - m - arm)); p.addLine(to: CGPoint(x: m, y: h - m)); p.addLine(to: CGPoint(x: m + arm, y: h - m))
                    p.move(to: CGPoint(x: w - m - arm, y: h - m)); p.addLine(to: CGPoint(x: w - m, y: h - m)); p.addLine(to: CGPoint(x: w - m, y: h - m - arm))
                }
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            }
            Image(systemName: "sparkles")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(color.opacity(0.85))
        }
        .frame(width: 92, height: 60)
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
        )
    }
}

// MARK: - 文本框样式

struct DarkTextEditor: View {
    @Binding var text: String
    var minHeight: CGFloat = 84
    var fontSize: CGFloat = 12.5

    var body: some View {
        TextEditor(text: $text)
            .font(.system(size: fontSize))
            .foregroundStyle(SATheme.text)
            .lineSpacing(3)
            .scrollContentBackground(.hidden)
            .padding(8)
            .frame(minHeight: minHeight)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.black.opacity(0.28))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )
    }
}
