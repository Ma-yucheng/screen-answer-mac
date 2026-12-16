import AppKit
import SwiftUI
import Combine

/// 无边框、非激活式浮窗基类（识别框边线 / 工具栏使用）。
final class OverlayPanel: NSPanel {
    var allowsKey = false

    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
}

/// 答案面板：可以接收键盘输入（追问框），但不会抢占原应用的激活状态。
final class AnswerFloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AnswerPanelController: NSObject {
    private let model: AppModel
    private var panel: AnswerFloatingPanel?
    private var observers: [NSObjectProtocol] = []
    private var cancellables = Set<AnyCancellable>()
    private var isProgrammaticResize = false

    init(model: AppModel) {
        self.model = model
        super.init()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .saShowAnswerPanel, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.show() }
        })
        observers.append(center.addObserver(forName: .saHideAnswerPanel, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.hide() }
        })
        model.$answerPanelExpanded
            .dropFirst()
            .sink { [weak self] expanded in
                Task { @MainActor [weak self] in self?.applyExpansion(expanded) }
            }
            .store(in: &cancellables)
    }

    private func ensurePanel() -> AnswerFloatingPanel {
        if let panel { return panel }
        let size = panelSize(expanded: model.answerPanelExpanded)
        let newPanel = AnswerFloatingPanel(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.title = "识屏解答"
        newPanel.identifier = NSUserInterfaceItemIdentifier("answer-panel")
        newPanel.isFloatingPanel = true
        newPanel.level = .floating
        newPanel.hidesOnDeactivate = false
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = true
        newPanel.isMovable = true
        newPanel.isMovableByWindowBackground = false
        newPanel.animationBehavior = .none
        newPanel.isReleasedWhenClosed = false
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        newPanel.appearance = NSAppearance(named: .darkAqua)
        newPanel.becomesKeyOnlyIfNeeded = false

        let hosting = FirstMouseHostingView(rootView: AnswerPanelView(model: model))
        hosting.frame = CGRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]
        newPanel.contentView = hosting
        panel = newPanel
        return newPanel
    }

    func show() {
        let panel = ensurePanel()
        let wasVisible = panel.isVisible
        // 即使面板已打开，只要它与识别框重叠或跑出屏幕，也重新摆放到合适位置。
        placeNearRegionIfNeeded(force: false)
        panel.orderFrontRegardless()
        if !wasVisible {
            panel.alphaValue = 0
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                panel.animator().alphaValue = 1
            }
        }
    }

    func hide() {
        panel?.orderOut(nil)
        panel?.alphaValue = 1
    }

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    private func panelSize(expanded: Bool) -> CGSize {
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let bounds = screen.visibleFrame
        let width: CGFloat = expanded ? 720 : 492
        let height: CGFloat = expanded ? 820 : 640
        return CGSize(
            width: min(width, max(380, bounds.width - 24)),
            height: min(height, max(360, bounds.height - 24))
        )
    }

    private func applyExpansion(_ expanded: Bool) {
        guard let panel, panel.isVisible else { return }
        let size = panelSize(expanded: expanded)
        let screen = FrameGeometry.screen(for: panel.frame)
        let bounds = screen.visibleFrame
        let margin: CGFloat = 8
        let old = panel.frame
        var x = old.minX
        var y = old.maxY - size.height
        x = min(max(x, bounds.minX + margin), max(bounds.minX + margin, bounds.maxX - size.width - margin))
        y = min(max(y, bounds.minY + margin), max(bounds.minY + margin, bounds.maxY - size.height - margin))
        panel.setFrame(CGRect(x: x, y: y, width: size.width, height: size.height), display: true, animate: true)
        panel.invalidateShadow()
    }

    private func placeNearRegionIfNeeded(force: Bool) {
        guard let panel else { return }
        let region = model.region
        let screen = FrameGeometry.screen(for: region)
        let bounds = screen.visibleFrame
        let size = panel.frame.size
        let current = panel.frame
        let margin: CGFloat = 8

        if !force {
            let clearlyOnScreen = NSScreen.screens.contains { s in
                let inter = s.visibleFrame.intersection(current)
                return !inter.isNull && inter.width > 160 && inter.height > 160
            }
            let overlapsRegion = current.insetBy(dx: 8, dy: 8).intersects(region)
            if clearlyOnScreen && !overlapsRegion { return }
        }

        let gap: CGFloat = 14
        let xBelow = min(max(region.minX, bounds.minX + margin), max(bounds.minX + margin, bounds.maxX - size.width - margin))
        let yBelow = region.minY - gap - size.height
        let ySide = min(max(region.minY, bounds.minY + margin), max(bounds.minY + margin, bounds.maxY - size.height - margin))

        let candidates: [CGPoint] = [
            CGPoint(x: xBelow, y: yBelow),                                       // 识别框下方
            CGPoint(x: region.maxX + gap, y: ySide),                            // 识别框右侧
            CGPoint(x: region.minX - gap - size.width, y: ySide),               // 识别框左侧
            CGPoint(x: xBelow, y: region.maxY + gap)                            // 识别框上方
        ]
        let fits: (CGPoint) -> Bool = { point in
            point.x >= bounds.minX + margin &&
            point.x + size.width <= bounds.maxX - margin &&
            point.y >= bounds.minY + margin &&
            point.y + size.height <= bounds.maxY - margin
        }
        if let point = candidates.first(where: fits) {
            panel.setFrameOrigin(point)
        } else {
            // 屏幕空间不足时退而求其次：靠右下角，仍保证整个面板在屏幕内。
            let x = max(bounds.minX + margin, bounds.maxX - size.width - margin)
            let y = max(bounds.minY + margin, bounds.minY + margin)
            panel.setFrameOrigin(CGPoint(x: x, y: y))
        }
        panel.invalidateShadow()
    }
}
