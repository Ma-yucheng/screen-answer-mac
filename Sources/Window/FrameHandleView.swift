import AppKit

/// 识别框边框的几何常量。
enum FrameChrome {
    static let hit: CGFloat = 14
    static let corner: CGFloat = 34
    static let cornerSpan: CGFloat = 12
    static let gap: CGFloat = 3

    static func handleFrames(for r: CGRect) -> [FrameHandle: CGRect] {
        var result: [FrameHandle: CGRect] = [:]
        let stripW = max(0, r.width - cornerSpan * 2)
        let stripH = max(0, r.height - cornerSpan * 2)
        result[.top] = CGRect(x: r.minX + cornerSpan, y: r.maxY, width: stripW, height: hit)
        result[.bottom] = CGRect(x: r.minX + cornerSpan, y: r.minY - hit, width: stripW, height: hit)
        result[.left] = CGRect(x: r.minX - hit, y: r.minY + cornerSpan, width: hit, height: stripH)
        result[.right] = CGRect(x: r.maxX, y: r.minY + cornerSpan, width: hit, height: stripH)
        let c = corner
        result[.topLeft] = CGRect(x: r.minX - 20, y: r.maxY - 16, width: c, height: c)
        result[.topRight] = CGRect(x: r.maxX - 14, y: r.maxY - 16, width: c, height: c)
        result[.bottomLeft] = CGRect(x: r.minX - 20, y: r.minY - 18, width: c, height: c)
        result[.bottomRight] = CGRect(x: r.maxX - 14, y: r.minY - 18, width: c, height: c)
        return result
    }
}

/// 识别框的一条边或一个角。每个可拖拽部件都是一个独立的小窗口，
/// 识别框内部完全不覆盖任何窗口，所以框内的点击、滚动始终属于原来的应用。
final class FrameHandleView: NSView {
    let handle: FrameHandle
    weak var controller: RecognitionFrameController?

    var accentColor: NSColor = NSColor(hex: "#4DD9FF") {
        didSet { needsDisplay = true }
    }
    var borderWidth: CGFloat = 3 {
        didSet { needsDisplay = true }
    }

    private var hovering = false
    private var trackingArea: NSTrackingArea?

    init(handle: FrameHandle) {
        self.handle = handle
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        canDrawSubviewsIntoLayer = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect]
        let area = NSTrackingArea(rect: bounds, options: options, owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: handle.cursor)
    }

    override func mouseEntered(with event: NSEvent) {
        hovering = true
        handle.cursor.set()
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovering = false
        NSCursor.arrow.set()
        needsDisplay = true
    }

    override func mouseMoved(with event: NSEvent) {
        handle.cursor.set()
    }

    override func mouseDown(with event: NSEvent) {
        handle.cursor.set()
        controller?.beginResize(handle: handle)
    }

    override func mouseDragged(with event: NSEvent) {
        controller?.continueResize()
    }

    override func mouseUp(with event: NSEvent) {
        controller?.endResize()
    }

    // MARK: 绘制

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)

        let line = borderWidth + (hovering ? 0.6 : 0)
        let accent = accentColor

        func stroke(_ path: NSBezierPath, width: CGFloat, color: NSColor) {
            path.lineWidth = width
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            color.setStroke()
            path.stroke()
        }

        func segment(_ a: CGPoint, _ b: CGPoint) {
            // 柔光
            let glow = NSBezierPath()
            glow.move(to: a); glow.line(to: b)
            stroke(glow, width: line + 7, color: accent.withAlphaComponent(hovering ? 0.26 : 0.16))
            // 暗色描边让亮线在任何背景上都清晰
            let under = NSBezierPath()
            under.move(to: a); under.line(to: b)
            stroke(under, width: line + 2, color: NSColor.black.withAlphaComponent(0.42))
            // 主线
            let main = NSBezierPath()
            main.move(to: a); main.line(to: b)
            stroke(main, width: line, color: accent.withAlphaComponent(0.98))
        }

        let w = bounds.width
        let h = bounds.height
        let g = FrameChrome.gap
        let half = borderWidth / 2

        switch handle {
        case .top:
            segment(CGPoint(x: 0, y: g + half), CGPoint(x: w, y: g + half))
        case .bottom:
            segment(CGPoint(x: 0, y: h - g - half), CGPoint(x: w, y: h - g - half))
        case .left:
            segment(CGPoint(x: w - g - half, y: 0), CGPoint(x: w - g - half, y: h))
        case .right:
            segment(CGPoint(x: g + half, y: 0), CGPoint(x: g + half, y: h))
        case .topLeft:
            let x0: CGFloat = 20, y0: CGFloat = 16
            segment(CGPoint(x: 2, y: y0 + g + half), CGPoint(x: w - 2, y: y0 + g + half))
            segment(CGPoint(x: x0 - g - half, y: 2), CGPoint(x: x0 - g - half, y: h - 2))
        case .topRight:
            let x0: CGFloat = 14, y0: CGFloat = 16
            segment(CGPoint(x: 2, y: y0 + g + half), CGPoint(x: w - 2, y: y0 + g + half))
            segment(CGPoint(x: x0 + g + half, y: 2), CGPoint(x: x0 + g + half, y: h - 2))
        case .bottomLeft:
            let x0: CGFloat = 20, y0: CGFloat = 18
            segment(CGPoint(x: 2, y: y0 - g - half), CGPoint(x: w - 2, y: y0 - g - half))
            segment(CGPoint(x: x0 - g - half, y: 2), CGPoint(x: x0 - g - half, y: h - 2))
        case .bottomRight:
            let x0: CGFloat = 14, y0: CGFloat = 18
            segment(CGPoint(x: 2, y: y0 - g - half), CGPoint(x: w - 2, y: y0 - g - half))
            segment(CGPoint(x: x0 + g + half, y: 2), CGPoint(x: x0 + g + half, y: h - 2))
        }
    }
}
