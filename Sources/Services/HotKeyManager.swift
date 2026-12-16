import AppKit
import Carbon.HIToolbox

/// 全局快捷键（Carbon RegisterEventHotKey），不需要辅助功能权限。
@MainActor
final class HotKeyManager {
    struct HotKey {
        let id: UInt32
        let keyCode: UInt32
        let modifiers: UInt32
    }

    static let captureID: UInt32 = 1
    static let toggleFrameID: UInt32 = 2

    private var handlerRef: EventHandlerRef?
    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var handlerInstalled = false

    private static let signature: OSType = 0x53414E53 // 'SANS'

    func register() {
        installHandlerIfNeeded()

        // ⌥⌘R 识别并解答 / 停止生成；⌥⌘B 显示或隐藏识别框
        register(hotKey: HotKey(id: Self.captureID, keyCode: UInt32(kVK_ANSI_R), modifiers: UInt32(cmdKey | optionKey)))
        register(hotKey: HotKey(id: Self.toggleFrameID, keyCode: UInt32(kVK_ANSI_B), modifiers: UInt32(cmdKey | optionKey)))
    }

    private func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        let callback: EventHandlerUPP = { _, event, _ in
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            if status == noErr {
                let id = hotKeyID.id
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .saHotKeyPressed, object: nil, userInfo: ["id": NSNumber(value: id)])
                }
            }
            return noErr
        }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), callback, 1, &eventType, nil, &handlerRef)
        handlerInstalled = (status == noErr)
    }

    private func register(hotKey: HotKey) {
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: hotKey.id)
        let status = RegisterEventHotKey(
            hotKey.keyCode,
            hotKey.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr, let ref {
            hotKeyRefs.append(ref)
        } else {
            NSLog("[ScreenAnswer] 注册全局快捷键失败 id=\(hotKey.id) status=\(status)")
        }
    }

    deinit {
        for ref in hotKeyRefs {
            if let ref { UnregisterEventHotKey(ref) }
        }
        if let handlerRef {
            RemoveEventHandler(handlerRef)
        }
    }
}

extension Notification.Name {
    static let saHotKeyPressed = Notification.Name("sa.hotkey.pressed")
}
