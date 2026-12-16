import AppKit
import SwiftUI
import Combine

/// 识别框：由 8 个可拖拽的小窗口 + 1 个工具栏浮窗组成。
/// 框内没有任何我们自己的窗口，因此不会阻挡原应用的点击与滚动。
@MainActor
final class RecognitionFrameController {
    private let model: AppModel
    private var handlePanels: [FrameHandle: OverlayPanel] = [:]
    private var handleViews: [FrameHandle: FrameHandleView] = [:]
    private var toolbarPanel: OverlayPanel?
    private var cancellables = Set<AnyCancellable>()
    private var observers: [NSObjectProtocol] = []

    private var resizeHandle: FrameHandle?
    private var resizeStartRegion: CGRect = .zero
    private var resizeStartMouse: NSPoint = .zero
    private var isFrameVisible = false
    private var isSuppressed = false

    init(model: AppModel) {
        self.model = model
        buildWindows()
        observeModel()
        updateAppearance()
        refreshVisibility()
    }

    /// 打开设置 / 历史 / 使用向导时暂时收起识别框，避免浮层盖住这些窗口；关闭后自动恢复。
    func setSuppressed(_ suppressed: Bool) {
        guard isSuppressed != suppressed else { return }
        isSuppressed = suppressed
        refreshVisibility()
    }

    // MARK: 创建窗口

    private func buildWindows() {
        for handle in FrameHandle.allCases {
            let panel = OverlayPanel(
                contentRect: .zero,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            configureOverlayPanel(panel)
            panel.hasShadow = false
            let view = FrameHandleView(handle: handle)
            view.controller = self
            view.accentColor = model.accentTheme.nsColor
            view.borderWidth = CGFloat(model.borderWidth)
            view.frame = CGRect(x: 0, y: 0, width: 10, height: 10)
            view.autoresizingMask = [.width, .height]
            panel.contentView = view
            panel.orderOut(nil)
            handlePanels[handle] = panel
            handleViews[handle] = view
        }

        let size = FrameToolbarView.size
        let panel = OverlayPanel(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        configureOverlayPanel(panel)
        panel.hasShadow = false
        panel.title = "识屏答题工具栏"
        let hosting = FirstMouseHostingView(rootView: FrameToolbarView(model: model))
        hosting.frame = CGRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        panel.orderOut(nil)
        toolbarPanel = panel
    }

    private func configureOverlayPanel(_ panel: NSPanel) {
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.acceptsMouseMovedEvents = true
        panel.becomesKeyOnlyIfNeeded = true
    }

    // MARK: 监听

    private func observeModel() {
        model.$region
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.layout() }
            }
            .store(in: &cancellables)

        model.$frameVisible
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.refreshVisibility() }
            }
            .store(in: &cancellables)

        model.$accentTheme
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.updateAppearance() }
            }
            .store(in: &cancellables)

        model.$borderWidth
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.updateAppearance() }
            }
            .store(in: &cancellables)

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let clamped = FrameGeometry.clamp(self.model.region)
                if clamped != self.model.region {
                    self.model.setRegion(clamped)
                    self.model.persistRegion()
                }
                self.layout()
            }
        })
    }

    private func updateAppearance() {
        let color = model.accentTheme.nsColor
        let width = CGFloat(model.borderWidth)
        for view in handleViews.values {
            view.accentColor = color
            view.borderWidth = width
        }
    }

    // MARK: 显示与布局

    private func refreshVisibility() {
        let visible = model.frameVisible && !isSuppressed
        isFrameVisible = visible
        if visible {
            layout()
            for handle in FrameHandle.allCases {
                handlePanels[handle]?.orderFrontRegardless()
            }
            toolbarPanel?.orderFrontRegardless()
        } else {
            for panel in handlePanels.values { panel.orderOut(nil) }
            toolbarPanel?.orderOut(nil)
            resizeHandle = nil
        }
    }

    private func layout() {
        let region = model.region
        let frames = FrameChrome.handleFrames(for: region)
        for (handle, panel) in handlePanels {
            guard let frame = frames[handle] else { continue }
            if panel.frame != frame {
                panel.setFrame(frame, display: true)
            }
            if let view = handleViews[handle] {
                view.needsDisplay = true
            }
        }
        if let toolbarPanel {
            let target = toolbarFrame(for: region)
            if toolbarPanel.frame != target {
                toolbarPanel.setFrame(target, display: true)
            }
        }
    }

    private func toolbarFrame(for region: CGRect) -> CGRect {
        let size = FrameToolbarView.size
        let screen = FrameGeometry.screen(for: region)
        let bounds = screen.visibleFrame
        let margin: CGFloat = 6
        let minX = bounds.minX + margin
        let maxX = max(minX, bounds.maxX - size.width - margin)
        let x = min(max(region.minX - 8, minX), maxX)
        let above = region.maxY + 16
        let below = region.minY - 16 - size.height
        let y: CGFloat
        if above + size.height <= bounds.maxY - 4 {
            y = above
        } else if below >= bounds.minY + 4 {
            y = below
        } else {
            y = min(max(above, bounds.minY + 4), max(bounds.minY + 4, bounds.maxY - size.height - 4))
        }
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }

    // MARK: 拖拽缩放（由边框小窗口的鼠标事件驱动）

    func beginResize(handle: FrameHandle) {
        resizeHandle = handle
        resizeStartRegion = model.region
        resizeStartMouse = NSEvent.mouseLocation
    }

    func continueResize() {
        guard let handle = resizeHandle else { return }
        let point = NSEvent.mouseLocation
        let delta = CGSize(width: point.x - resizeStartMouse.x, height: point.y - resizeStartMouse.y)
        let region = FrameGeometry.resizedRegion(from: resizeStartRegion, handle: handle, delta: delta)
        model.setRegion(region)
        layout()
    }

    func endResize() {
        guard resizeHandle != nil else { return }
        resizeHandle = nil
        model.persistRegion()
    }
}
