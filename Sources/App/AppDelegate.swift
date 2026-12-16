import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let model = AppModel.shared

    private var statusItem: NSStatusItem!
    private var frameController: RecognitionFrameController!
    private var answerPanel: AnswerPanelController!
    private var settingsController: SettingsWindowController!
    private var historyController: HistoryWindowController!
    private var welcomeController: WelcomeWindowController!
    private let hotKeyManager = HotKeyManager()
    private var observers: [NSObjectProtocol] = []
    private var cancellables = Set<AnyCancellable>()

    private var debugLogging: Bool {
        ProcessInfo.processInfo.environment["SA_DEBUG_LOG"] == "1"
    }

    private func log(_ message: @autoclosure () -> String) {
        guard debugLogging else { return }
        print("[ScreenAnswer] " + message())
        fflush(stdout)
    }

    // MARK: 生命周期

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupMainMenu()

        setupStatusItem()
        frameController = RecognitionFrameController(model: model)
        answerPanel = AnswerPanelController(model: model)
        settingsController = SettingsWindowController(model: model)
        historyController = HistoryWindowController(model: model)
        welcomeController = WelcomeWindowController(
            model: model,
            onOpenSettings: { [weak self] in self?.openSettings() },
            onShowFrame: { [weak self] in self?.model.setFrameVisible(true) }
        )
        settingsController.onVisibilityChange = { [weak self] in self?.updateOverlaySuppression() }
        historyController.onVisibilityChange = { [weak self] in self?.updateOverlaySuppression() }
        welcomeController.onVisibilityChange = { [weak self] in self?.updateOverlaySuppression() }
        setupNotifications()
        hotKeyManager.register()
        observeModelForStatusItem()
        model.refreshLoginItemStatus()

        // 普通启动时总是把识别框显示出来，避免用户重新打开应用后只看到菜单栏图标、以为应用不见了。
        if !model.testMode && !model.frameVisible {
            model.setFrameVisible(true)
        }

        log("启动，region=\(model.region) frameVisible=\(model.frameVisible) testMode=\(model.testMode)")

        let needsPermission = !model.testMode && !PermissionService.screenRecordingGranted
        if !model.hasSeenWelcome || needsPermission {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                self?.welcomeController.show()
            }
        }
        if needsPermission {
            // 普通启动且未授权时，主动通过 ScreenCaptureKit 触发系统授权窗口；授权后若仍未生效则打开设置页。
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { [weak self] in
                guard let self, !self.model.testMode, !PermissionService.screenRecordingGranted else { return }
                Task { @MainActor in
                    let granted = await PermissionService.requestScreenRecording()
                    if !granted {
                        PermissionService.openScreenRecordingSettings()
                    }
                }
            }
        }
        handleLaunchArguments()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.flushPendingAPIKey()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // 从 Finder / 桌面快捷方式再次打开时，确保识别框回到屏幕上。
        model.setFrameVisible(true)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // MARK: 主菜单（无菜单栏的菜单栏应用也需要「编辑」菜单，系统才会把 ⌘C/⌘V/⌘A 转发给输入框）

    private func setupMainMenu() {
        let mainMenu = NSMenu(title: "主菜单")

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "识屏答题")
        appMenu.addItem(NSMenuItem(title: "退出识屏答题", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(NSMenuItem(title: "撤销", action: Selector(("undo:")), keyEquivalent: "z"))
        let redoItem = NSMenuItem(title: "重做", action: Selector(("redo:")), keyEquivalent: "z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "剪切", action: Selector(("cut:")), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "复制", action: Selector(("copy:")), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "粘贴", action: Selector(("paste:")), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "全选", action: Selector(("selectAll:")), keyEquivalent: "a"))
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApp.mainMenu = mainMenu
    }

    // MARK: 启动参数（调试 / 自动化测试用）

    private func handleLaunchArguments() {
        let args = CommandLine.arguments
        func after(_ seconds: Double, _ block: @escaping @MainActor () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                Task { @MainActor in block() }
            }
        }
        if args.contains("--open-settings") {
            after(0.8) { [weak self] in self?.openSettings() }
        }
        if args.contains("--open-history") {
            after(0.9) { [weak self] in self?.openHistory() }
        }
        if args.contains("--show-welcome") {
            after(0.8) { [weak self] in self?.welcomeController.show() }
        }
        if args.contains("--show-panel") {
            after(0.7) { [weak self] in self?.answerPanel.show() }
        }
        if args.contains("--expand-panel") {
            model.answerPanelExpanded = true
        }
        if let index = args.firstIndex(of: "--capture-delay"), index + 1 < args.count, let delay = Double(args[index + 1]) {
            after(delay) { [weak self] in self?.model.triggerCapture() }
        }
        if args.contains("--capture") {
            after(1.4) { [weak self] in self?.model.triggerCapture() }
        }
        if args.contains("--auto") {
            after(1.0) { [weak self] in self?.model.setAutoWatch(true) }
        }
        if let index = args.firstIndex(of: "--follow-up"), index + 1 < args.count {
            let text = args[index + 1]
            scheduleFollowUp(text: text)
        }
        if let index = args.firstIndex(of: "--load-latest-history"), index + 1 < args.count, args[index + 1] == "1" {
            after(0.8) { [weak self] in
                guard let self, let first = self.model.history.first else { return }
                self.model.loadHistoryEntry(first)
            }
        }
        if let index = args.firstIndex(of: "--test-connection"), index + 1 < args.count, args[index + 1] == "1" {
            after(0.8) { [weak self] in
                guard let self else { return }
                Task { @MainActor in
                    await self.model.testConnection()
                    let result = self.model.connectionTestResult
                    let payload: [String: Any] = [
                        "success": result?.success ?? false,
                        "message": result?.message ?? "no result"
                    ]
                    try? JSONSerialization.data(withJSONObject: payload, options: .prettyPrinted)
                        .write(to: URL(fileURLWithPath: "/tmp/screenanswer-connection-test.json"))
                }
            }
        }
        if let index = args.firstIndex(of: "--ocr-selftest"), index + 1 < args.count {
            let path = args[index + 1]
            after(0.6) {
                Task { @MainActor in
                    let result = await OCRService.recognizeFile(path)
                    let payload: [String: Any] = ["text": result.text, "lines": result.lines]
                    try? JSONSerialization.data(withJSONObject: payload, options: .prettyPrinted)
                        .write(to: URL(fileURLWithPath: "/tmp/screenanswer-ocr-selftest.json"))
                }
            }
        }
    }

    /// 测试辅助：等第一次回答完成后再发送一条追问。
    private func scheduleFollowUp(text: String) {
        model.$phase
            .filter { $0 == .done }
            .prefix(1)
            .sink { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    Task { @MainActor [weak self] in
                        self?.model.sendFollowUp(text)
                    }
                }
            }
            .store(in: &cancellables)
    }

    // MARK: 状态栏

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.imagePosition = .imageLeading
            button.title = " 识屏"
            button.font = NSFont.systemFont(ofSize: 11, weight: .medium)
            button.toolTip = "识屏答题"
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        updateStatusItem()
    }

    private func observeModelForStatusItem() {
        model.$phase
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.updateStatusItem() }
            }
            .store(in: &cancellables)
        model.$autoWatch
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.updateStatusItem() }
            }
            .store(in: &cancellables)
        model.$frameVisible
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.updateStatusItem() }
            }
            .store(in: &cancellables)
    }

    private func updateStatusItem() {
        guard let button = statusItem?.button else { return }
        let symbol: String
        if model.phase.isBusy {
            symbol = "hourglass"
        } else if model.autoWatch {
            symbol = "eye.fill"
        } else {
            symbol = "viewfinder"
        }
        let config = NSImage.SymbolConfiguration(pointSize: 14.5, weight: .semibold)
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "识屏答题")?.withSymbolConfiguration(config)
        image?.isTemplate = true
        button.image = image
        button.imagePosition = .imageLeading
        button.title = " 识屏"

        var tips: [String] = ["识屏答题"]
        if model.phase.isBusy {
            tips.append(model.phase.title + "…")
        }
        if model.autoWatch {
            let interval = model.autoInterval == model.autoInterval.rounded()
                ? "\(Int(model.autoInterval)) 秒"
                : String(format: "%.1f 秒", model.autoInterval)
            tips.append("自动识别中（每 \(interval)）")
        }
        if !model.frameVisible {
            tips.append("识别框已隐藏（⌥⌘B 显示）")
        }
        button.toolTip = tips.joined(separator: " · ")
    }

    // MARK: 状态栏菜单

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let frameItem = NSMenuItem(
            title: model.frameVisible ? "隐藏识别框  ⌥⌘B" : "显示识别框  ⌥⌘B",
            action: #selector(menuToggleFrame),
            keyEquivalent: ""
        )
        frameItem.target = self
        menu.addItem(frameItem)

        let captureItem = NSMenuItem(
            title: model.phase.isBusy ? "停止生成  ⌥⌘R" : "立即识别并解答  ⌥⌘R",
            action: #selector(menuCapture),
            keyEquivalent: ""
        )
        captureItem.target = self
        menu.addItem(captureItem)

        let autoItem = NSMenuItem(title: "自动识别", action: #selector(menuToggleAuto), keyEquivalent: "")
        autoItem.target = self
        autoItem.state = model.autoWatch ? .on : .off
        menu.addItem(autoItem)

        let intervalMenu = NSMenu()
        for value in AppModel.allowedIntervals {
            let title = value == value.rounded() ? "\(Int(value)) 秒" : String(format: "%.1f 秒", value)
            let item = NSMenuItem(title: title, action: #selector(menuSetInterval(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = NSNumber(value: value)
            item.state = model.autoInterval == value ? .on : .off
            intervalMenu.addItem(item)
        }
        let intervalItem = NSMenuItem(title: "自动识别间隔", action: nil, keyEquivalent: "")
        intervalItem.submenu = intervalMenu
        menu.addItem(intervalItem)

        let modeMenu = NSMenu()
        for mode in AnswerMode.allCases {
            let item = NSMenuItem(title: mode.title + " · " + mode.subtitle, action: #selector(menuSetMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = model.answerMode == mode ? .on : .off
            modeMenu.addItem(item)
        }
        let modeItem = NSMenuItem(title: "解答模式", action: nil, keyEquivalent: "")
        modeItem.submenu = modeMenu
        menu.addItem(modeItem)

        menu.addItem(.separator())

        let panelItem = NSMenuItem(title: "显示答案面板", action: #selector(menuShowPanel), keyEquivalent: "")
        panelItem.target = self
        menu.addItem(panelItem)

        let historyItem = NSMenuItem(title: "历史记录…", action: #selector(menuOpenHistory), keyEquivalent: "")
        historyItem.target = self
        menu.addItem(historyItem)

        let welcomeItem = NSMenuItem(title: "使用向导…", action: #selector(menuOpenWelcome), keyEquivalent: "")
        welcomeItem.target = self
        menu.addItem(welcomeItem)

        let settingsItem = NSMenuItem(title: "设置…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        settingsItem.keyEquivalentModifierMask = [.command]
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出识屏答题", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        quitItem.keyEquivalentModifierMask = [.command]
        menu.addItem(quitItem)
    }

    @objc private func menuToggleFrame() {
        model.toggleFrameVisible()
    }

    @objc private func menuCapture() {
        model.triggerCapture()
    }

    @objc private func menuToggleAuto() {
        model.toggleAutoWatch()
    }

    @objc private func menuSetInterval(_ sender: NSMenuItem) {
        guard let number = sender.representedObject as? NSNumber else { return }
        model.autoInterval = number.doubleValue
    }

    @objc private func menuSetMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = AnswerMode(rawValue: raw) else { return }
        model.answerMode = mode
    }

    @objc private func menuShowPanel() {
        answerPanel.show()
    }

    @objc private func menuOpenHistory() {
        openHistory()
    }

    @objc private func menuOpenWelcome() {
        welcomeController.show()
    }

    @objc private func menuOpenSettings() {
        openSettings()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    // MARK: 打开各窗口

    private func openSettings() {
        settingsController.show()
    }

    private func openHistory() {
        historyController.show()
    }

    private func updateOverlaySuppression() {
        let suppressed = settingsController.isShown || historyController.isShown || welcomeController.isShown
        if suppressed, model.autoWatch {
            model.setAutoWatch(false)
        }
        frameController.setSuppressed(suppressed)
    }

    // MARK: 通知与快捷键

    private func setupNotifications() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .saOpenSettings, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.openSettings() }
        })
        observers.append(center.addObserver(forName: .saOpenHistory, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.openHistory() }
        })
        observers.append(center.addObserver(forName: .saOpenWelcome, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.welcomeController.show() }
        })
        observers.append(center.addObserver(forName: .saHotKeyPressed, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?["id"] as? NSNumber)?.uint32Value ?? 0
            Task { @MainActor [weak self] in self?.handleHotKey(id) }
        })
    }

    private func handleHotKey(_ id: UInt32) {
        switch id {
        case HotKeyManager.captureID:
            model.triggerCapture()
        case HotKeyManager.toggleFrameID:
            model.toggleFrameVisible()
        default:
            break
        }
    }
}
