import Foundation
import AppKit
import ImageIO

/// 历史记录与截图文件保存在本机 Application Support 中。
final class HistoryStore {
    let baseDirectory: URL
    let imagesDirectory: URL
    private let entriesURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(baseDirectory: URL? = nil) {
        let fm = FileManager.default
        if let baseDirectory {
            self.baseDirectory = baseDirectory
        } else {
            let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
            self.baseDirectory = appSupport.appendingPathComponent("ScreenAnswer", isDirectory: true)
        }
        self.imagesDirectory = self.baseDirectory.appendingPathComponent("history", isDirectory: true)
        self.entriesURL = self.baseDirectory.appendingPathComponent("history.json")
        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        try? fm.createDirectory(at: self.baseDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
    }

    func loadEntries() -> [HistoryEntry] {
        guard let data = try? Data(contentsOf: entriesURL) else { return [] }
        let entries = (try? decoder.decode([HistoryEntry].self, from: data)) ?? []
        return entries.sorted { $0.updatedAt > $1.updatedAt }
    }

    func saveEntries(_ entries: [HistoryEntry]) {
        guard let data = try? encoder.encode(entries) else { return }
        try? data.write(to: entriesURL, options: .atomic)
    }

    @discardableResult
    func writeImage(_ data: Data, id: UUID) -> String? {
        let filename = "\(id.uuidString).jpg"
        let url = imagesDirectory.appendingPathComponent(filename)
        do {
            try data.write(to: url, options: .atomic)
            return filename
        } catch {
            return nil
        }
    }

    func imageURL(named filename: String) -> URL {
        imagesDirectory.appendingPathComponent(filename)
    }

    func loadImageData(named filename: String) -> Data? {
        try? Data(contentsOf: imageURL(named: filename))
    }

    func deleteImage(named filename: String) {
        try? FileManager.default.removeItem(at: imageURL(named: filename))
    }

    func removeAllImages() {
        let fm = FileManager.default
        if let files = try? fm.contentsOfDirectory(at: imagesDirectory, includingPropertiesForKeys: nil) {
            for file in files {
                try? fm.removeItem(at: file)
            }
        }
    }
}

/// 历史缩略图的小型缓存，避免每次重绘都读盘。
final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, NSImage>()

    func image(at url: URL, maxPixelSize: CGFloat = 240) -> NSImage? {
        let key = "\(url.path)|\(Int(maxPixelSize))" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        cache.setObject(image, forKey: key)
        return image
    }
}

/// 截图缩放与编码。
enum ImageUtils {
    static func jpegData(from image: CGImage, maxPixelSize: CGFloat = 2000, quality: CGFloat = 0.9) -> Data? {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        var targetWidth = width
        var targetHeight = height
        let longest = max(width, height)
        if longest > maxPixelSize {
            let scale = maxPixelSize / longest
            targetWidth = max(1, (width * scale).rounded())
            targetHeight = max(1, (height * scale).rounded())
        }
        let rendered: CGImage
        if Int(targetWidth) == image.width && Int(targetHeight) == image.height {
            rendered = image
        } else {
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: nil,
                width: Int(targetWidth),
                height: Int(targetHeight),
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
            guard let scaled = ctx.makeImage() else { return nil }
            rendered = scaled
        }
        let rep = NSBitmapImageRep(cgImage: rendered)
        return rep.representation(using: .jpeg, properties: [.compressionFactor: quality])
    }

    static func base64JPEG(from image: CGImage, maxPixelSize: CGFloat = 2000) -> String? {
        jpegData(from: image, maxPixelSize: maxPixelSize, quality: 0.9)?.base64EncodedString()
    }

    static func base64JPEG(from data: Data) -> String {
        data.base64EncodedString()
    }
}

/// 亮度指纹：用于自动识别时判断画面是否变化。
enum ImageSignature {
    private static let side = 64

    static func compute(from image: CGImage) -> [Double] {
        let count = side * side
        var pixels = [UInt8](repeating: 0, count: count * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        pixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(
                data: buffer.baseAddress,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            ctx.interpolationQuality = .medium
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        var lums = [Double]()
        lums.reserveCapacity(count)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i])
            let g = Double(pixels[i + 1])
            let b = Double(pixels[i + 2])
            lums.append((0.299 * r + 0.587 * g + 0.114 * b) / 255.0)
        }
        return lums
    }

    static func difference(_ lhs: [Double], _ rhs: [Double]) -> Double {
        guard lhs.count == rhs.count, !lhs.isEmpty else { return 1 }
        var sum = 0.0
        for i in 0..<lhs.count {
            sum += abs(lhs[i] - rhs[i])
        }
        return sum / Double(lhs.count)
    }
}
