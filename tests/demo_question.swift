import AppKit

/// 测试用「在线测验」演示窗口：固定在指定屏幕区域，可定时切换题目，用来验证截图、OCR、自动识别。
final class DemoView: NSView {
    var variant = 0 { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    private let questions: [(title: String, stem: String, options: [String], hint: String)] = [
        (
            "第 12 题 · 定积分",
            "求定积分 ∫₀¹ x² dx 的值。",
            ["A. 1/3", "B. 1/2", "C. 1/4", "D. 2/3"],
            "请选择正确选项，并写出简要步骤。"
        ),
        (
            "第 13 题 · 导数",
            "已知函数 f(x) = x² + 2x，求 f′(1) 的值。",
            ["A. 2", "B. 3", "C. 4", "D. 5"],
            "先求导函数，再代入 x = 1。"
        )
    ]

    override func draw(_ dirtyRect: NSRect) {
        let q = questions[variant % questions.count]
        NSColor.white.setFill()
        bounds.fill()

        // 顶部栏
        NSColor(calibratedRed: 0.06, green: 0.12, blue: 0.23, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 48).fill()
        drawText("在线测验 · 第 12 题", at: CGPoint(x: 28, y: 13), font: .systemFont(ofSize: 16, weight: .semibold), color: .white)
        drawText("单选题", at: CGPoint(x: bounds.width - 130, y: 14), font: .systemFont(ofSize: 13, weight: .semibold), color: NSColor(calibratedRed: 0.55, green: 0.86, blue: 1.0, alpha: 1))
        drawText("00:48", at: CGPoint(x: bounds.width - 64, y: 15), font: .monospacedDigitSystemFont(ofSize: 13, weight: .medium), color: NSColor(calibratedWhite: 1, alpha: 0.75))

        // 题目
        drawText(q.title, at: CGPoint(x: 28, y: 72), font: .systemFont(ofSize: 13, weight: .semibold), color: NSColor(calibratedRed: 0.12, green: 0.44, blue: 0.78, alpha: 1))
        drawText(q.stem, at: CGPoint(x: 28, y: 100), width: bounds.width - 56, font: .systemFont(ofSize: 23, weight: .semibold), color: NSColor(calibratedWhite: 0.08, alpha: 1))

        // 选项 2x2
        let colW = (bounds.width - 56 - 20) / 2
        for (i, option) in q.options.enumerated() {
            let col = i % 2
            let row = i / 2
            let x = 28 + CGFloat(col) * (colW + 20)
            let y = 172 + CGFloat(row) * 60
            let box = NSRect(x: x, y: y, width: colW, height: 44)
            NSColor(calibratedWhite: 0.965, alpha: 1).setFill()
            NSBezierPath(roundedRect: box, xRadius: 9, yRadius: 9).fill()
            NSColor(calibratedWhite: 0.86, alpha: 1).setStroke()
            let border = NSBezierPath(roundedRect: box, xRadius: 9, yRadius: 9)
            border.lineWidth = 1
            border.stroke()
            drawText(option, at: CGPoint(x: x + 16, y: y + 11), font: .systemFont(ofSize: 16, weight: .medium), color: NSColor(calibratedWhite: 0.1, alpha: 1))
        }

        // 提示
        drawText(q.hint, at: CGPoint(x: 28, y: 300), font: .systemFont(ofSize: 14, weight: .regular), color: NSColor(calibratedWhite: 0.42, alpha: 1))
        NSColor(calibratedRed: 0.12, green: 0.44, blue: 0.78, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 28, y: 352, width: 132, height: 38), xRadius: 9, yRadius: 9).fill()
        drawText("提交答案", at: CGPoint(x: 52, y: 361), font: .systemFont(ofSize: 15, weight: .semibold), color: .white)
    }

    private func drawText(_ text: String, at point: CGPoint, width: CGFloat? = nil, font: NSFont, color: NSColor) {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 6
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style
        ]
        let string = NSAttributedString(string: text, attributes: attributes)
        if let width {
            string.draw(with: NSRect(x: point.x, y: point.y, width: width, height: 120), options: [.usesLineFragmentOrigin, .usesFontLeading])
        } else {
            string.draw(at: point)
        }
    }
}

final class DemoDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var timer: DispatchSourceTimer?
    var cycle: TimeInterval = 0
    var activity: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        var frame = CGRect(x: 220, y: 330, width: 700, height: 420)
        if let i = args.firstIndex(of: "--frame"), i + 4 < args.count,
           let x = Double(args[i + 1]), let y = Double(args[i + 2]), let w = Double(args[i + 3]), let h = Double(args[i + 4]) {
            frame = CGRect(x: x, y: y, width: w, height: h)
        }
        if let i = args.firstIndex(of: "--cycle"), i + 1 < args.count, let value = Double(args[i + 1]) {
            cycle = value
        }
        let view = DemoView(frame: CGRect(origin: .zero, size: frame.size))
        view.autoresizingMask = [.width, .height]
        window = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "在线测验 - 演示窗口"
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = view
        window.isReleasedWhenClosed = false
        window.level = .normal
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        if cycle > 0 {
            activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "demo question cycle")
            let source = DispatchSource.makeTimerSource(queue: .main)
            source.schedule(deadline: .now() + cycle, repeating: cycle)
            source.setEventHandler { [weak self] in
                guard let self, let demo = self.window.contentView as? DemoView else { return }
                demo.variant = (demo.variant + 1) % 2
            }
            source.resume()
            timer = source
        }
    }
}

let demoApp = NSApplication.shared
let demoDelegate = DemoDelegate()
demoApp.delegate = demoDelegate
demoApp.setActivationPolicy(.accessory)
demoApp.run()
