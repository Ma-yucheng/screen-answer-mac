import Foundation
import CoreGraphics
import ImageIO

struct OCRResult {
    let text: String
    let lines: [String]

    static let empty = OCRResult(text: "", lines: [])
}

/// 本地 OCR：通过独立的 ocr-helper 子进程调用 macOS Vision。
/// 这样即使 Vision / Metal 在异常环境（例如无 GPU 的虚拟机或受限沙盒）中失败，主应用也不会崩溃。
enum OCRService {
    static func recognize(_ image: CGImage) async -> OCRResult {
        await Task.detached(priority: .userInitiated) {
            recognizeSync(image)
        }.value
    }

    /// 供自检 / 测试：直接从图片文件执行本地 OCR。
    static func recognizeFile(_ path: String) async -> OCRResult {
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return .empty
        }
        return await recognize(image)
    }

    private static func recognizeSync(_ image: CGImage) -> OCRResult {
        // 自动化测试可以注入 OCR 文本，用来验证「仅文字」模式与界面展示。
        if let override = ProcessInfo.processInfo.environment["SA_OCR_OVERRIDE"], !override.isEmpty {
            let lines = override.components(separatedBy: "\n")
            return OCRResult(text: override, lines: lines)
        }
        guard let helper = helperURL() else { return .empty }
        guard let data = ImageUtils.jpegData(from: image, maxPixelSize: 2200, quality: 0.92) else { return .empty }

        let fm = FileManager.default
        let imageURL = fm.temporaryDirectory.appendingPathComponent("screenanswer-ocr-\(UUID().uuidString).jpg")
        do {
            try data.write(to: imageURL, options: .atomic)
        } catch {
            return .empty
        }
        defer { try? fm.removeItem(at: imageURL) }

        // 先让 Vision 自动选择设备；如果子进程退出码非 0（例如 Metal 初始化失败），再用 CPU 模式重试一次。
        let attempts: [(mode: String, level: String)] = [("default", "accurate"), ("cpu", "accurate")]
        for attempt in attempts {
            if let lines = runHelper(helper: helper, imagePath: imageURL.path, mode: attempt.mode, level: attempt.level, timeout: 3.5) {
                guard !lines.isEmpty else { return .empty } // 成功运行但画面里没有文字
                return OCRResult(text: lines.joined(separator: "\n"), lines: lines)
            }
        }
        return .empty
    }

    private static func helperURL() -> URL? {
        guard let executable = Bundle.main.executableURL else { return nil }
        let helper = executable.deletingLastPathComponent().appendingPathComponent("ocr-helper")
        return FileManager.default.isExecutableFile(atPath: helper.path) ? helper : nil
    }

    /// 返回 nil 表示助手失败或超时；返回数组（可能为空）表示成功。
    private static func runHelper(helper: URL, imagePath: String, mode: String, level: String, timeout: TimeInterval) -> [String]? {
        let process = Process()
        process.executableURL = helper
        process.arguments = [imagePath, mode, level]
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }

        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.05)
            if process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
            return nil
        }
        guard process.terminationStatus == 0 else { return nil }
        let data = outPipe.fileHandleForReading.readDataToEndOfFile()
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let lines = object["lines"] as? [String] else {
            return nil
        }
        return lines
    }
}
