// 生成「识屏答题」应用图标：深蓝底 + 四角取景框 + 渐变对话气泡 + 星芒。
// 用法：swiftc -O Tools/make-icon.swift -o .build/make-icon && (cd 项目根目录) .build/make-icon
import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let canvas: CGFloat = 1024

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255
    let g = CGFloat((hex >> 8) & 0xFF) / 255
    let b = CGFloat(hex & 0xFF) / 255
    return CGColor(red: r, green: g, blue: b, alpha: alpha)
}

func linearGradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: locations)!
}

func starPath(center: CGPoint, radius: CGFloat, innerRatio: CGFloat = 0.24) -> CGPath {
    let path = CGMutablePath()
    let points = 8
    for i in 0..<points {
        let angle = -CGFloat.pi / 2 + CGFloat(i) * (CGFloat.pi * 2 / CGFloat(points))
        let r = i % 2 == 0 ? radius : radius * innerRatio
        let p = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
    }
    path.closeSubpath()
    return path
}

func roundedRectPath(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func drawIcon(in ctx: CGContext, size: CGFloat) {
    let scale = size / canvas
    ctx.scaleBy(x: scale, y: scale)
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let body = CGRect(x: 72, y: 72, width: 880, height: 880)
    let bodyPath = roundedRectPath(body, radius: 200)

    // 1. 深蓝渐变底盘
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    let backdrop = linearGradient([color(0x1B315C), color(0x0B1426), color(0x070C18)], [0, 0.55, 1])
    ctx.drawLinearGradient(backdrop, start: CGPoint(x: 180, y: 900), end: CGPoint(x: 860, y: 110), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

    // 左上青色柔光与右下紫色柔光（线性渐变，不会出现硬边）
    let glowTop = linearGradient([color(0x4DD9FF, alpha: 0.24), color(0x4DD9FF, alpha: 0)], [0, 1])
    ctx.drawLinearGradient(glowTop, start: CGPoint(x: 140, y: 930), end: CGPoint(x: 560, y: 480), options: [])
    let glowBottom = linearGradient([color(0x7C6CFF, alpha: 0.22), color(0x7C6CFF, alpha: 0)], [0, 1])
    ctx.drawLinearGradient(glowBottom, start: CGPoint(x: 880, y: 110), end: CGPoint(x: 470, y: 560), options: [])

    // 内侧高光描边
    ctx.setStrokeColor(color(0xFFFFFF, alpha: 0.12))
    ctx.setLineWidth(5)
    ctx.addPath(roundedRectPath(body.insetBy(dx: 5, dy: 5), radius: 195))
    ctx.strokePath()
    ctx.restoreGState()

    let simplified = size <= 48

    // 2. 取景框四角
    let box = CGRect(x: 238, y: 238, width: 548, height: 548)
    let arm: CGFloat = 152
    let lineWidth: CGFloat = simplified ? 72 : 62
    let brackets = CGMutablePath()
    // 左上
    brackets.move(to: CGPoint(x: box.minX, y: box.minY + arm))
    brackets.addLine(to: CGPoint(x: box.minX, y: box.minY))
    brackets.addLine(to: CGPoint(x: box.minX + arm, y: box.minY))
    // 右上
    brackets.move(to: CGPoint(x: box.maxX - arm, y: box.minY))
    brackets.addLine(to: CGPoint(x: box.maxX, y: box.minY))
    brackets.addLine(to: CGPoint(x: box.maxX, y: box.minY + arm))
    // 左下
    brackets.move(to: CGPoint(x: box.minX, y: box.maxY - arm))
    brackets.addLine(to: CGPoint(x: box.minX, y: box.maxY))
    brackets.addLine(to: CGPoint(x: box.minX + arm, y: box.maxY))
    // 右下
    brackets.move(to: CGPoint(x: box.maxX - arm, y: box.maxY))
    brackets.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
    brackets.addLine(to: CGPoint(x: box.maxX, y: box.maxY - arm))

    // 取景框阴影
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 40, color: color(0x000000, alpha: 0.45))
    ctx.addPath(brackets)
    ctx.setLineWidth(lineWidth)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setStrokeColor(color(0xF2F8FF, alpha: 0.95))
    ctx.strokePath()
    ctx.restoreGState()

    // 取景框轻微渐变高光：上白下青
    ctx.saveGState()
    ctx.addPath(brackets)
    ctx.setLineWidth(lineWidth * 0.48)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let bracketShine = linearGradient([color(0xFFFFFF, alpha: 0.55), color(0x4DD9FF, alpha: 0.22)], [0, 1])
    ctx.drawLinearGradient(bracketShine, start: CGPoint(x: 512, y: 800), end: CGPoint(x: 512, y: 220), options: [])
    ctx.restoreGState()

    // 3. 渐变对话气泡 + 尾巴
    let bubbleRect = CGRect(x: 350, y: 408, width: 324, height: 232)
    let bubblePath = roundedRectPath(bubbleRect, radius: 78)
    let tail = CGMutablePath()
    tail.move(to: CGPoint(x: 392, y: 436))
    tail.addQuadCurve(to: CGPoint(x: 470, y: 424), control: CGPoint(x: 430, y: 430))
    tail.addLine(to: CGPoint(x: 374, y: 330))
    tail.addQuadCurve(to: CGPoint(x: 392, y: 436), control: CGPoint(x: 400, y: 366))
    tail.closeSubpath()
    let bubbleGradient = linearGradient([color(0x7FF0FF), color(0x4DC8FF), color(0x7078FF)], [0, 0.5, 1])

    func fillBubble(_ path: CGPath) {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 46, color: color(0x04101E, alpha: 0.5))
        ctx.addPath(path)
        ctx.clip()
        ctx.drawLinearGradient(bubbleGradient, start: CGPoint(x: 350, y: 660), end: CGPoint(x: 680, y: 380), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }
    fillBubble(bubblePath)
    fillBubble(tail)

    // 气泡顶部高光
    ctx.saveGState()
    ctx.addPath(bubblePath)
    ctx.clip()
    let bubbleShine = linearGradient([color(0xFFFFFF, alpha: 0.34), color(0xFFFFFF, alpha: 0)], [0, 1])
    ctx.drawLinearGradient(bubbleShine, start: CGPoint(x: 512, y: 640), end: CGPoint(x: 512, y: 520), options: [])
    ctx.restoreGState()

    // 4. 气泡里的星芒
    let bigStar = starPath(center: CGPoint(x: 504, y: 520), radius: 92, innerRatio: 0.25)
    let smallStar = starPath(center: CGPoint(x: 612, y: 476), radius: 34, innerRatio: 0.26)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: color(0x062039, alpha: 0.35))
    ctx.setFillColor(color(0x07162B))
    ctx.addPath(bigStar)
    ctx.fillPath()
    ctx.setFillColor(color(0x0B2340, alpha: 0.92))
    ctx.addPath(smallStar)
    ctx.fillPath()
    ctx.restoreGState()

    if !simplified {
        // 小亮点
        ctx.setFillColor(color(0xFFFFFF, alpha: 0.85))
        ctx.addPath(starPath(center: CGPoint(x: 438, y: 586), radius: 15, innerRatio: 0.28))
        ctx.fillPath()
    }
}

func renderPNG(size: Int) -> Data? {
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    ctx.interpolationQuality = .high
    drawIcon(in: ctx, size: CGFloat(size))
    guard let image = ctx.makeImage() else { return nil }
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
    return data as Data
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let buildDir = root.appendingPathComponent(".build", isDirectory: true)
try? FileManager.default.createDirectory(at: buildDir, withIntermediateDirectories: true)
let iconset = buildDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let variants: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

for (size, name) in variants {
    guard let data = renderPNG(size: size) else {
        FileHandle.standardError.write("render failed: \(name)\n".data(using: .utf8)!)
        exit(1)
    }
    try data.write(to: iconset.appendingPathComponent(name))
}

if let preview = renderPNG(size: 1024) {
    try? preview.write(to: buildDir.appendingPathComponent("AppIcon-preview.png"))
}

let resources = root.appendingPathComponent("Resources", isDirectory: true)
try? FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
let icnsURL = resources.appendingPathComponent("AppIcon.icns")
let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconset.path, "-o", icnsURL.path]
try proc.run()
proc.waitUntilExit()
if proc.terminationStatus == 0 {
    print("wrote \(icnsURL.path)")
} else {
    FileHandle.standardError.write("iconutil failed\n".data(using: .utf8)!)
    exit(1)
}
