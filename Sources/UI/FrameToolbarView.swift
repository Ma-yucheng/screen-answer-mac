import SwiftUI
import AppKit

struct FrameToolbarView: View {
    @ObservedObject var model: AppModel

    static let size = CGSize(width: 480, height: 62)
    private let pillHeight: CGFloat = 46
    private let inset: CGFloat = 8

    var body: some View {
        HStack(spacing: 5) {
            FrameDragGrip(model: model)
                .frame(width: 18, height: 30)

            ToolbarActionButton(model: model)

            ToolbarModeMenu(model: model)

            ToolbarToggleButton(
                title: model.thinking.isEnabled ? "思考" : "极速",
                icon: "brain.head.profile",
                active: model.thinking.isEnabled,
                activeColor: model.accentTheme.color,
                help: "深度思考：\(model.thinking.title)。点击在思考与极速之间切换。",
                action: { model.toggleThinkingQuick() }
            )

            ToolbarToggleButton(
                title: "自动",
                icon: "eye",
                active: model.autoWatch,
                activeColor: Color(hex: "#4ADE80"),
                help: "自动识别框内内容变化并解答（每 \(intervalLabel) 检查一次）",
                action: { model.toggleAutoWatch() }
            )

            Spacer(minLength: 0)

            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(width: 1, height: 20)
                .padding(.horizontal, 2)

            HoverIconButton(systemName: "gearshape", help: "设置", size: 28, iconSize: 12.5) {
                NotificationCenter.default.post(name: .saOpenSettings, object: nil)
            }

            HoverIconButton(systemName: "xmark", help: "隐藏识别框（⌥⌘B 可再次显示）", size: 28, iconSize: 12) {
                model.setFrameVisible(false)
            }
        }
        .padding(.horizontal, 10)
        .frame(width: Self.size.width - inset * 2, height: pillHeight)
        .background(
            ZStack {
                VisualEffectView(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                LinearGradient(
                    colors: [
                        Color(hex: "#111D35").opacity(0.88),
                        Color(hex: "#070D1A").opacity(0.94)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 9, x: 0, y: 5)
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
    }

    private var intervalLabel: String {
        let value = model.autoInterval
        return value == value.rounded() ? "\(Int(value)) 秒" : String(format: "%.1f 秒", value)
    }
}

// MARK: - 主按钮

struct ToolbarActionButton: View {
    @ObservedObject var model: AppModel
    @StateObject private var hover = HoverState()

    var body: some View {
        let busy = model.phase.isBusy
        Button(action: { model.triggerCapture() }) {
            HStack(spacing: 5) {
                Image(systemName: busy ? "stop.fill" : "sparkles")
                    .font(.system(size: 11, weight: .bold))
                Text(busy ? "停止" : "解答")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(busy ? Color(hex: "#1B0A0A") : Color(hex: "#04101B"))
            .padding(.horizontal, 12)
            .frame(height: 31)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: busy
                                ? [Color(hex: "#FF9B9B"), Color(hex: "#FF7474")]
                                : [model.accentTheme.color, model.accentTheme.secondaryColor],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8)
            )
            .brightness(hover.isHovering ? 0.07 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovering = $0 }
        .help(busy ? "停止生成（⌥⌘R）" : "识别框选内容并解答（⌥⌘R）")
    }
}

// MARK: - 模式菜单

struct ToolbarModeMenu: View {
    @ObservedObject var model: AppModel
    @StateObject private var hover = HoverState()

    var body: some View {
        Menu {
            ForEach(AnswerMode.allCases) { mode in
                Button {
                    model.answerMode = mode
                } label: {
                    if model.answerMode == mode {
                        Label(mode.title + " · " + mode.subtitle, systemImage: "checkmark")
                    } else {
                        Label(mode.title + " · " + mode.subtitle, systemImage: mode.icon)
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: model.answerMode.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(model.accentTheme.color)
                Text(model.answerMode.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(SATheme.text)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(SATheme.textTertiary)
            }
            .padding(.horizontal, 9)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.white.opacity(hover.isHovering ? 0.10 : 0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { hover.isHovering = $0 }
        .help("切换解答模式")
    }
}

// MARK: - 开关按钮

struct ToolbarToggleButton: View {
    let title: String
    let icon: String
    let active: Bool
    let activeColor: Color
    let help: String
    let action: () -> Void

    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundStyle(active ? activeColor : (hover.isHovering ? SATheme.text : SATheme.textSecondary))
            .padding(.horizontal, 8)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(active ? activeColor.opacity(0.15) : Color.white.opacity(hover.isHovering ? 0.09 : 0.0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(active ? activeColor.opacity(0.32) : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovering = $0 }
        .help(help)
    }
}

// MARK: - 拖动识别框的手柄（AppKit 直接追踪鼠标，避免 SwiftUI 手势在非激活窗口中的不确定性）

struct FrameDragGrip: NSViewRepresentable {
    let model: AppModel

    func makeNSView(context: Context) -> DragGripNSView {
        let view = DragGripNSView()
        view.model = model
        return view
    }

    func updateNSView(_ nsView: DragGripNSView, context: Context) {
        nsView.model = model
    }
}

@MainActor
final class DragGripNSView: NSView {
    weak var model: AppModel?
    private var startRegion: CGRect = .zero
    private var startMouse: NSPoint = .zero
    private var dragging = false
    private var hovering = false
    private var trackingArea: NSTrackingArea?

    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseEntered(with event: NSEvent) {
        hovering = true
        NSCursor.openHand.set()
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovering = false
        if !dragging { NSCursor.arrow.set() }
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        guard let model else { return }
        dragging = true
        startRegion = model.region
        startMouse = NSEvent.mouseLocation
        NSCursor.closedHand.set()
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragging, let model else { return }
        let point = NSEvent.mouseLocation
        let delta = CGSize(width: point.x - startMouse.x, height: point.y - startMouse.y)
        model.setRegion(startRegion.offsetBy(dx: delta.width, dy: delta.height))
    }

    override func mouseUp(with event: NSEvent) {
        guard dragging, let model else { return }
        dragging = false
        model.persistRegion()
        NSCursor.openHand.set()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        // 三行短横线：可拖动的握把
        let path = NSBezierPath()
        let centerX = bounds.midX
        let centerY = bounds.midY
        for i in -1...1 {
            let y = centerY + CGFloat(i) * 5
            path.move(to: CGPoint(x: centerX - 5.5, y: y))
            path.line(to: CGPoint(x: centerX + 5.5, y: y))
        }
        path.lineWidth = 1.8
        path.lineCapStyle = .round
        NSColor.white.withAlphaComponent(dragging ? 0.92 : (hovering ? 0.82 : 0.46)).setStroke()
        path.stroke()
    }
}
