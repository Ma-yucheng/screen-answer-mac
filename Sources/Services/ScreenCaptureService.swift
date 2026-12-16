import Foundation
import AppKit
import CoreGraphics
import ScreenCaptureKit

enum ScreenCaptureError: LocalizedError {
    case permissionDenied
    case noDisplay
    case invalidRegion
    case captureFailed(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "没有屏幕录制权限。请在 系统设置 › 隐私与安全性 › 录屏与系统录音 中打开「识屏答题」的开关。"
        case .noDisplay:
            return "没有找到可截取的显示器。"
        case .invalidRegion:
            return "识别框区域无效，请调整后重试。"
        case .captureFailed(let reason):
            return "截取屏幕失败：\(reason)"
        }
    }
}

@MainActor
enum PermissionService {
    static var screenRecordingGranted: Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// 触发系统屏幕录制授权。
    /// macOS 27 起 `CGRequestScreenCaptureAccess()` 可能既不弹窗也不把应用登记到设置列表，
    /// 所以先通过 ScreenCaptureKit 请求共享内容——这会弹出系统授权窗口，并把本应用加入
    /// 「系统设置 › 隐私与安全性 › 录屏与系统录音」的列表。
    @discardableResult
    static func requestScreenRecording() async -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }
        do {
            _ = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            // 未授权 / 用户拒绝时会抛错；授权提示通常已经显示
        }
        if CGPreflightScreenCaptureAccess() { return true }
        // 补充调用旧 API（旧版 macOS 上直接弹窗；macOS 27 上通常无操作）
        _ = CGRequestScreenCaptureAccess()
        return CGPreflightScreenCaptureAccess()
    }

    static func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// 只截取识别框内的画面，并排除应用自身的浮窗（识别框、工具栏、答案面板）。
@MainActor
enum ScreenCaptureService {
    static func capture(region: CGRect) async throws -> CGImage {
        guard region.width >= 8, region.height >= 8 else { throw ScreenCaptureError.invalidRegion }
        if !PermissionService.screenRecordingGranted {
            let granted = await PermissionService.requestScreenRecording()
            if !granted {
                throw ScreenCaptureError.permissionDenied
            }
        }

        let screen = FrameGeometry.screen(for: region)
        guard let displayNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            throw ScreenCaptureError.noDisplay
        }
        let displayID = CGDirectDisplayID(displayNumber.uint32Value)
        let x = region.minX - screen.frame.minX
        let yFromTop = screen.frame.maxY - region.maxY
        let localRect = CGRect(x: max(0, x), y: max(0, yFromTop), width: region.width, height: region.height)

        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else {
                throw ScreenCaptureError.noDisplay
            }
            let pid = ProcessInfo.processInfo.processIdentifier
            let ownWindows = content.windows.filter { $0.owningApplication?.processID == pid }
            let filter = SCContentFilter(display: display, excludingWindows: ownWindows)

            let scale: CGFloat
            if screen.frame.width > 0 {
                scale = CGFloat(display.width) / screen.frame.width
            } else {
                scale = screen.backingScaleFactor
            }
            let pixelWidth = max(1, Int((region.width * scale).rounded()))
            let pixelHeight = max(1, Int((region.height * scale).rounded()))

            let config = SCStreamConfiguration()
            config.sourceRect = localRect
            config.width = pixelWidth
            config.height = pixelHeight
            config.showsCursor = false
            config.capturesAudio = false
            config.queueDepth = 1

            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            return image
        } catch let error as ScreenCaptureError {
            throw error
        } catch {
            let nsError = error as NSError
            // ScreenCaptureKit 在权限被收回或尚未生效时可能返回 -3801 等错误。
            if nsError.domain == SCStreamErrorDomain && (nsError.code == -3801 || nsError.code == -3802) {
                throw ScreenCaptureError.permissionDenied
            }
            throw ScreenCaptureError.captureFailed(error.localizedDescription)
        }
    }
}
