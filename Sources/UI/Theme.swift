import SwiftUI
import AppKit

// MARK: - 颜色

extension NSColor {
    convenience init(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: text).scanHexInt64(&value)
        let r, g, b, a: CGFloat
        if text.count == 8 {
            r = CGFloat((value >> 24) & 0xFF) / 255.0
            g = CGFloat((value >> 16) & 0xFF) / 255.0
            b = CGFloat((value >> 8) & 0xFF) / 255.0
            a = CGFloat(value & 0xFF) / 255.0
        } else {
            r = CGFloat((value >> 16) & 0xFF) / 255.0
            g = CGFloat((value >> 8) & 0xFF) / 255.0
            b = CGFloat(value & 0xFF) / 255.0
            a = 1.0
        }
        self.init(srgbRed: r, green: g, blue: b, alpha: a)
    }
}

extension Color {
    init(hex: String, opacity: Double = 1.0) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: text).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

extension AccentTheme {
    var color: Color { Color(hex: hex) }
    var secondaryColor: Color { Color(hex: secondaryHex) }
}

enum SATheme {
    static let background = Color(hex: "#070C17")
    static let backgroundLift = Color(hex: "#0C1425")
    static let card = Color(hex: "#111B2E")
    static let cardHover = Color(hex: "#17233A")
    static let stroke = Color.white.opacity(0.08)
    static let strokeStrong = Color.white.opacity(0.14)
    static let text = Color(hex: "#EEF3FC")
    static let textSecondary = Color(hex: "#98A6BE")
    static let textTertiary = Color(hex: "#66758D")
    static let success = Color(hex: "#4ADE80")
    static let warning = Color(hex: "#FBBF24")
    static let danger = Color(hex: "#F87171")
}

// MARK: - 背景

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
    }
}

/// 深色毛玻璃 + 主题色微光的浮窗背景。
struct PanelBackdrop: View {
    var accent: AccentTheme

    var body: some View {
        ZStack {
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow, state: .active)
            LinearGradient(
                colors: [Color(hex: "#111B30").opacity(0.93), Color(hex: "#070C17").opacity(0.97)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [accent.color.opacity(0.17), accent.secondaryColor.opacity(0.05), Color.clear],
                center: .topTrailing,
                startRadius: 8,
                endRadius: 420
            )
            RadialGradient(
                colors: [accent.secondaryColor.opacity(0.08), Color.clear],
                center: .bottomLeading,
                startRadius: 8,
                endRadius: 360
            )
        }
    }
}

/// 应用窗口统一使用的深色渐变背景。
struct AppBackground: View {
    var body: some View {
        ZStack {
            SATheme.background
            RadialGradient(
                colors: [Color(hex: "#1A2B52").opacity(0.75), Color.clear],
                center: .topLeading,
                startRadius: 20,
                endRadius: 620
            )
            RadialGradient(
                colors: [Color(hex: "#0E3B46").opacity(0.42), Color.clear],
                center: .bottomTrailing,
                startRadius: 20,
                endRadius: 560
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - 品牌标识

struct BrandMark: View {
    var size: CGFloat = 28
    var theme: AccentTheme = .aurora

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [theme.color, theme.secondaryColor],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
                .strokeBorder(Color.white.opacity(0.28), lineWidth: max(0.6, size * 0.03))
            Image(systemName: "viewfinder")
                .font(.system(size: size * 0.52, weight: .heavy))
                .foregroundStyle(Color(hex: "#06101E"))
            Image(systemName: "sparkle")
                .font(.system(size: size * 0.24, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.95))
                .offset(x: size * 0.29, y: -size * 0.27)
        }
        .frame(width: size, height: size)
        .shadow(color: theme.color.opacity(0.35), radius: size * 0.22, x: 0, y: size * 0.08)
    }
}

// MARK: - 按钮

/// 轻量本地 UI 状态（当前工具链不含 SwiftUI 的 @State 宏，因此用 ObservableObject 承载局部状态）。
final class HoverState: ObservableObject {
    @Published var isHovering = false
}

struct HoverIconButton: View {
    let systemName: String
    var help: String = ""
    var tint: Color = SATheme.textSecondary
    var size: CGFloat = 28
    var iconSize: CGFloat = 12.5
    var active: Bool = false
    var activeColor: Color = SATheme.success
    let action: () -> Void

    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(active ? activeColor : (hover.isHovering ? SATheme.text : tint))
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: size * 0.31, style: .continuous)
                        .fill(active ? activeColor.opacity(0.14) : (hover.isHovering ? Color.white.opacity(0.10) : Color.clear))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovering = $0 }
        .help(help)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = SATheme.success
    var horizontal: CGFloat = 16
    var vertical: CGFloat = 8
    var corner: CGFloat = 10
    var fontSize: CGFloat = 13

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: fontSize, weight: .semibold, design: .rounded))
            .foregroundStyle(Color(hex: "#061018"))
            .padding(.horizontal, horizontal)
            .padding(.vertical, vertical)
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [color, color.opacity(0.82)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8)
            )
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var horizontal: CGFloat = 14
    var vertical: CGFloat = 7
    var corner: CGFloat = 10
    var fontSize: CGFloat = 12.5
    var tint: Color = SATheme.text

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: fontSize, weight: .medium))
            .foregroundStyle(tint.opacity(configuration.isPressed ? 0.75 : 1))
            .padding(.horizontal, horizontal)
            .padding(.vertical, vertical)
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.12 : 0.065))
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - 设置卡片

struct SettingsCard<Content: View>: View {
    var title: String?
    var subtitle: String?
    var icon: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                HStack(alignment: .center, spacing: 8) {
                    if let icon {
                        Image(systemName: icon)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color(hex: "#7DD3FC"))
                    }
                    Text(title)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(SATheme.text)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(SATheme.textTertiary)
                    }
                }
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(SATheme.card.opacity(0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(SATheme.stroke, lineWidth: 1)
        )
    }
}

/// 设置页里的小标签 + 说明文字。
struct SettingHint: View {
    let text: String
    var icon: String? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .medium))
                    .padding(.top, 1.5)
            }
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 11.5))
        .foregroundStyle(SATheme.textTertiary)
        .lineSpacing(2)
    }
}

// MARK: - 原生输入控件外观

struct DarkFieldModifier: ViewModifier {
    var corner: CGFloat = 9

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(SATheme.text)
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color.black.opacity(0.28))
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )
    }
}

/// 非激活浮窗里的 SwiftUI 内容：允许「第一次点击」直接落到按钮、菜单等控件上，
/// 而不只是把窗口激活。否则用户需要点两次工具栏按钮。
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
}

// MARK: - 拖拽区域（让无边框浮窗可被拖动）

struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override var acceptsFirstResponder: Bool { false }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }

    func makeNSView(context: Context) -> DragView {
        DragView()
    }

    func updateNSView(_ nsView: DragView, context: Context) {}
}

// MARK: - 小工具

extension View {
    func darkField(corner: CGFloat = 9) -> some View {
        modifier(DarkFieldModifier(corner: corner))
    }

    @ViewBuilder
    func hideScrollBackground() -> some View {
        if #available(macOS 13.0, *) {
            self.scrollContentBackground(.hidden)
        } else {
            self
        }
    }
}
