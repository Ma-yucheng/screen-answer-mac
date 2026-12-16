import AppKit

// 菜单栏应用入口。NSApplication 的事件循环必须在主线程启动。
MainActor.assumeIsolated {
    let application = NSApplication.shared
    let appDelegate = AppDelegate()
    application.delegate = appDelegate
    application.setActivationPolicy(.accessory)
    application.run()
}
