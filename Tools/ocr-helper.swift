import Foundation
import Vision
import ImageIO
import CoreGraphics

// 独立的本地 OCR 助手：由主程序以子进程方式调用。
// 即使 Vision / Metal 在异常环境下崩溃，也不会影响主应用。
// 用法：ocr-helper <image-path> [default|cpu] [accurate|fast]

let args = CommandLine.arguments
guard args.count >= 2 else {
    FileHandle.standardError.write(Data("missing image path\n".utf8))
    exit(64)
}
let imagePath = args[1]
let mode = args.count > 2 ? args[2] : "default"
let levelArg = args.count > 3 ? args[3] : "accurate"

let url = URL(fileURLWithPath: imagePath)
guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    FileHandle.standardError.write(Data("cannot read image\n".utf8))
    exit(65)
}

let request = VNRecognizeTextRequest()
request.recognitionLevel = (levelArg == "fast") ? .fast : .accurate
request.usesLanguageCorrection = true
request.recognitionLanguages = ["zh-Hans", "en-US"]
if #available(macOS 13.0, *) {
    request.automaticallyDetectsLanguage = true
}
if mode == "cpu" {
    request.usesCPUOnly = true
}

let handler = VNImageRequestHandler(cgImage: image, options: [:])
do {
    try handler.perform([request])
} catch {
    FileHandle.standardError.write(Data("vision error: \(error.localizedDescription)\n".utf8))
    exit(66)
}

let observations = request.results ?? []
let sorted = observations.sorted { lhs, rhs in
    let ly = lhs.boundingBox.midY
    let ry = rhs.boundingBox.midY
    if abs(ly - ry) > 0.012 { return ly > ry }
    return lhs.boundingBox.minX < rhs.boundingBox.minX
}
var lines: [String] = []
for observation in sorted {
    guard let candidate = observation.topCandidates(1).first else { continue }
    let line = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
    if !line.isEmpty { lines.append(line) }
}
let payload: [String: Any] = [
    "text": lines.joined(separator: "\n"),
    "lines": lines
]
do {
    let data = try JSONSerialization.data(withJSONObject: payload, options: [])
    FileHandle.standardOutput.write(data)
    exit(0)
} catch {
    FileHandle.standardError.write(Data("encode error\n".utf8))
    exit(67)
}
