import AppKit
import SwiftUI

/// 普通应用窗口（设置、历史、引导）的统一配置。
@MainActor
class AppWindowController: NSObject, NSWindowDelegate {
    let model: AppModel
    private(set) var window: NSWindow?
    var onClose: (() -> Void)?
    var onVisibilityChange: (() -> Void)?
    private var activationObservers: [NSObjectProtocol] = []

    static let elevatedLevel = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)

    var isShown: Bool {
        window?.isVisible ?? false
    }

    init(model: AppModel) {
        self.model = model
        super.init()
        let center = NotificationCenter.default
        activationObservers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.applyActivationLevel(active: true) }
        })
        activationObservers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.applyActivationLevel(active: false) }
        })
    }

    private func applyActivationLevel(active: Bool) {
        guard let window, window.isVisible else { return }
        window.level = active ? Self.elevatedLevel : .normal
    }

    func makeWindow(contentSize: CGSize, title: String, identifier: String, resizable: Bool = false) -> NSWindow {
        let style: NSWindow.StyleMask = resizable ? [.titled, .closable, .miniaturizable, .resizable] : [.titled, .closable, .miniaturizable]
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: contentSize),
            styleMask: style,
            backing: .buffered,
            defer: false
        )
        window.title = title
        window.identifier = NSUserInterfaceItemIdentifier(identifier)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(hex: "#070C17")
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = false
        window.collectionBehavior = [.fullScreenAuxiliary]
        window.contentMinSize = contentSize
        window.contentMaxSize = resizable ? NSSize(width: 4000, height: 4000) : contentSize
        window.setContentSize(contentSize)
        window.center()
        self.window = window
        return window
    }

    func present() {
        guard let window else { return }
        if let screen = window.screen ?? NSScreen.main {
            let bounds = screen.visibleFrame
            var frame = window.frame
            frame.origin.x = min(max(frame.minX, bounds.minX), max(bounds.minX, bounds.maxX - frame.width))
            frame.origin.y = min(max(frame.minY, bounds.minY), max(bounds.minY, bounds.maxY - frame.height))
            window.setFrame(frame, display: false)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.level = Self.elevatedLevel
        window.makeKeyAndOrderFront(nil)
        onVisibilityChange?()
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
        onVisibilityChange?()
    }
}

// MARK: - 设置窗口

@MainActor
final class SettingsWindowController: AppWindowController {
    private var isBuilt = false

    func show() {
        if !isBuilt {
            let size = CGSize(width: 800, height: 640)
            let window = makeWindow(contentSize: size, title: "识屏答题 · 设置", identifier: "settings-window")
            let hosting = NSHostingView(rootView: SettingsView(model: model))
            hosting.frame = CGRect(origin: .zero, size: size)
            hosting.autoresizingMask = [.width, .height]
            window.contentView = hosting
            isBuilt = true
        }
        present()
    }
}

// MARK: - 历史窗口

@MainActor
final class HistoryWindowController: AppWindowController {
    private var isBuilt = false
    private var observers: [NSObjectProtocol] = []

    override init(model: AppModel) {
        super.init(model: model)
        observers.append(NotificationCenter.default.addObserver(forName: .saHideHistory, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.hide() }
        })
    }

    func show() {
        if !isBuilt {
            let window = makeWindow(contentSize: CGSize(width: 470, height: 620), title: "历史记录", identifier: "history-window")
            let hosting = NSHostingView(rootView: HistoryView(model: model))
            hosting.frame = CGRect(origin: .zero, size: CGSize(width: 470, height: 620))
            hosting.autoresizingMask = [.width, .height]
            window.contentView = hosting
            isBuilt = true
        }
        present()
    }

    func hide() {
        window?.orderOut(nil)
        window?.level = .normal
        onVisibilityChange?()
    }
}

// MARK: - 引导窗口

@MainActor
final class WelcomeWindowController: AppWindowController {
    private var isBuilt = false
    private let onOpenSettings: () -> Void
    private let onShowFrame: () -> Void

    init(model: AppModel, onOpenSettings: @escaping () -> Void, onShowFrame: @escaping () -> Void) {
        self.onOpenSettings = onOpenSettings
        self.onShowFrame = onShowFrame
        super.init(model: model)
        self.onClose = { [weak self] in
            guard let self else { return }
            self.model.hasSeenWelcome = true
        }
    }

    func show() {
        if !isBuilt {
            let size = CGSize(width: 720, height: 600)
            let window = makeWindow(contentSize: size, title: "欢迎使用识屏答题", identifier: "welcome-window")
            let root = WelcomeView(
                model: model,
                onOpenSettings: { [weak self] in
                    self?.onOpenSettings()
                },
                onFinish: { [weak self] in
                    guard let self else { return }
                    self.onShowFrame()
                    self.model.hasSeenWelcome = true
                    self.window?.close()
                }
            )
            let hosting = NSHostingView(rootView: root)
            hosting.frame = CGRect(origin: .zero, size: size)
            hosting.autoresizingMask = [.width, .height]
            window.contentView = hosting
            isBuilt = true
        }
        present()
    }

    func hide() {
        window?.close()
    }
}
