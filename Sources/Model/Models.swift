import Foundation
import CoreGraphics
import AppKit

// MARK: - 答题模式

enum AnswerMode: String, CaseIterable, Codable, Identifiable {
    case smart
    case quick
    case detailed
    case translate
    case summary
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smart: return "智能解答"
        case .quick: return "只要答案"
        case .detailed: return "详细解析"
        case .translate: return "中英翻译"
        case .summary: return "要点总结"
        case .custom: return "自定义"
        }
    }

    var icon: String {
        switch self {
        case .smart: return "sparkles"
        case .quick: return "bolt.fill"
        case .detailed: return "list.number"
        case .translate: return "character.book.closed"
        case .summary: return "text.alignleft"
        case .custom: return "slider.horizontal.3"
        }
    }

    var subtitle: String {
        switch self {
        case .smart: return "答案 + 关键步骤"
        case .quick: return "只给最终结论"
        case .detailed: return "分步推导与解析"
        case .translate: return "中文与英文互译"
        case .summary: return "提炼核心要点"
        case .custom: return "使用你自己的指令"
        }
    }

    var instruction: String {
        switch self {
        case .smart:
            return "请识别框选区域的完整内容。如果其中包含题目，请先明确给出答案，再用简洁但完整的步骤说明理由；如果有多个小题，请逐一作答。如果内容不是题目，请概括其要点，并直接回答其中提出的问题。"
        case .quick:
            return "请识别框选区域的题目，只给出最终答案。如果有多个小题，请按顺序列出。不要写解题过程或多余解释。"
        case .detailed:
            return "请识别框选区域的题目，给出详细解析：先说明题意与已知条件，再分步推导，最后明确写出最终答案。必要时指出易错点。"
        case .translate:
            return "请识别框选区域内的全部文字。如果原文主要是中文，请翻译成自然、准确的英文；否则翻译成简体中文。先给出译文，再在需要时简要列出关键词。保留原文的段落与公式格式。"
        case .summary:
            return "请识别框选区域内的内容，提炼成简洁的要点列表，并指出其中最关键的结论或需要回答的问题。"
        case .custom:
            return "请根据我框选的内容，给出准确、清晰的回答。"
        }
    }

    static let defaultCustomPrompt = "请解答我框选区域内的内容：先给出结论，再说明必要的步骤。"
}

// MARK: - 思考强度

enum ThinkingLevel: String, CaseIterable, Codable, Identifiable {
    case off
    case low
    case high
    case max

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return "极速（不思考）"
        case .low: return "思考 · 低"
        case .high: return "思考 · 高"
        case .max: return "思考 · 最高"
        }
    }

    var shortTitle: String {
        switch self {
        case .off: return "极速"
        case .low: return "低"
        case .high: return "高"
        case .max: return "最高"
        }
    }

    var detail: String {
        switch self {
        case .off: return "关闭思考，响应最快，适合简单题目"
        case .low: return "轻量思考，速度与准确率平衡"
        case .high: return "较充分的推理，适合复杂题目"
        case .max: return "最大推理强度，耗时最长"
        }
    }

    var isEnabled: Bool { self != .off }

    /// 传给 DeepSeek 的 reasoning_effort 值
    var effort: String? {
        switch self {
        case .off: return nil
        case .low: return "low"
        case .high: return "high"
        case .max: return "max"
        }
    }
}

// MARK: - 识别框主题

enum AccentTheme: String, CaseIterable, Codable, Identifiable {
    case aurora
    case mint
    case violet
    case sunset
    case rose

    var id: String { rawValue }

    var name: String {
        switch self {
        case .aurora: return "极光青"
        case .mint: return "薄荷绿"
        case .violet: return "紫罗兰"
        case .sunset: return "落日橙"
        case .rose: return "樱花粉"
        }
    }

    var hex: String {
        switch self {
        case .aurora: return "#4DD9FF"
        case .mint: return "#43E0B0"
        case .violet: return "#A78BFA"
        case .sunset: return "#FFAE57"
        case .rose: return "#FF7EB6"
        }
    }

    var secondaryHex: String {
        switch self {
        case .aurora: return "#7C8CFF"
        case .mint: return "#38C7FF"
        case .violet: return "#6FA8FF"
        case .sunset: return "#FF7B8A"
        case .rose: return "#C99BFF"
        }
    }

    var nsColor: NSColor { NSColor(hex: hex) }
}

// MARK: - 自动识别灵敏度

enum ChangeSensitivity: String, CaseIterable, Codable, Identifiable {
    case sensitive
    case standard
    case relaxed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sensitive: return "灵敏"
        case .standard: return "标准"
        case .relaxed: return "保守"
        }
    }

    var threshold: Double {
        switch self {
        case .sensitive: return 0.002
        case .standard: return 0.005
        case .relaxed: return 0.020
        }
    }
}

// MARK: - 运行阶段与错误

enum AnswerPhase: Equatable {
    case idle
    case capturing
    case recognizing
    case thinking
    case answering
    case done
    case stopped
    case failed

    var isBusy: Bool {
        switch self {
        case .capturing, .recognizing, .thinking, .answering:
            return true
        default:
            return false
        }
    }

    var title: String {
        switch self {
        case .idle: return "就绪"
        case .capturing: return "正在截取屏幕"
        case .recognizing: return "正在识别内容"
        case .thinking: return "正在深度思考"
        case .answering: return "正在作答"
        case .done: return "已完成"
        case .stopped: return "已停止生成"
        case .failed: return "未完成"
        }
    }
}

enum FailureKind: Equatable {
    case noAPIKey
    case screenPermission
    case network
    case auth
    case balance
    case rateLimit
    case server
    case config
    case other
}

struct AnswerFailure: Equatable {
    let kind: FailureKind
    let title: String
    let message: String
    let detail: String?

    init(kind: FailureKind, title: String, message: String, detail: String? = nil) {
        self.kind = kind
        self.title = title
        self.message = message
        self.detail = detail
    }

    static func noAPIKey() -> AnswerFailure {
        AnswerFailure(
            kind: .noAPIKey,
            title: "还没有配置 API Key",
            message: "请在设置中填入 DeepSeek API Key，然后点击重试。Key 只保存在本机应用目录。"
        )
    }

    static func screenPermission() -> AnswerFailure {
        AnswerFailure(
            kind: .screenPermission,
            title: "需要屏幕录制权限",
            message: "请在 系统设置 › 隐私与安全性 › 录屏与系统录音 中打开「识屏答题」的开关。若列表里没有该应用，或开关打开后又弹回，请点列表下方的「+」手动选择桌面上的「识屏答题」；若是旧条目，先用「−」移除再重新添加。"
        )
    }
}

// MARK: - 对话与历史

struct ConversationTurn: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    /// nil 表示首次提问（使用模式指令）；非 nil 表示用户追问内容。
    var userText: String?
    var answer: String = ""
    var reasoning: String = ""

    var hasAnswer: Bool {
        !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct HistoryEntry: Codable, Identifiable, Equatable {
    var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var ocrText: String
    var mode: AnswerMode
    var model: String
    var imageFile: String?
    var baseInstruction: String
    var turns: [ConversationTurn]
    var sentImage: Bool

    var previewText: String {
        let ocr = ocrText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !ocr.isEmpty {
            return ocr.replacingOccurrences(of: "\n", with: " ")
        }
        if let firstQuestion = turns.first(where: { $0.userText != nil })?.userText {
            return firstQuestion
        }
        return "图片题目"
    }

    var lastAnswer: String {
        turns.last(where: { $0.hasAnswer })?.answer ?? ""
    }

    /// 历史列表用的纯文本回答预览（去掉常见的 Markdown 标记）。
    var plainAnswerPreview: String {
        var text = lastAnswer
        text = text.replacingOccurrences(of: "```", with: " ")
        text = text.replacingOccurrences(of: "$$", with: " ")
        text = text.replacingOccurrences(of: "**", with: "")
        text = text.replacingOccurrences(of: "__", with: "")
        text = text.replacingOccurrences(of: "`", with: "")
        let lines = text.components(separatedBy: .newlines).map { line -> String in
            var l = line.trimmingCharacters(in: .whitespaces)
            while l.hasPrefix("#") { l.removeFirst() }
            l = l.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix(">") { l.removeFirst(); l = l.trimmingCharacters(in: .whitespaces) }
            return l
        }
        return lines.filter { !$0.isEmpty }.joined(separator: " ")
    }
}

/// 当前正在查看 / 追问的会话（引用类型，便于流式更新）。
final class ActiveConversation {
    let id: UUID
    var createdAt: Date
    var updatedAt: Date
    var ocrText: String
    var mode: AnswerMode
    var model: String
    var baseInstruction: String
    var sentImage: Bool
    var imageData: Data?
    var imageFile: String?
    var turns: [ConversationTurn]

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        ocrText: String = "",
        mode: AnswerMode,
        model: String,
        baseInstruction: String,
        sentImage: Bool,
        imageData: Data? = nil,
        imageFile: String? = nil,
        turns: [ConversationTurn] = []
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.ocrText = ocrText
        self.mode = mode
        self.model = model
        self.baseInstruction = baseInstruction
        self.sentImage = sentImage
        self.imageData = imageData
        self.imageFile = imageFile
        self.turns = turns
    }

    var hasAnyAnswer: Bool {
        turns.contains(where: { $0.hasAnswer })
    }

    func makeHistoryEntry() -> HistoryEntry {
        HistoryEntry(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            ocrText: ocrText,
            mode: mode,
            model: model,
            imageFile: imageFile,
            baseInstruction: baseInstruction,
            turns: turns,
            sentImage: sentImage
        )
    }
}

// MARK: - 识别框几何

enum FrameGeometry {
    static let minSize = CGSize(width: 220, height: 140)

    static func screen(for rect: CGRect) -> NSScreen {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return NSScreen.main ?? NSScreen.screens[0] }
        var best: NSScreen?
        var bestArea: CGFloat = -1
        for screen in screens {
            let inter = screen.visibleFrame.intersection(rect)
            let area = inter.isNull ? 0 : inter.width * inter.height
            if area > bestArea {
                bestArea = area
                best = screen
            }
        }
        if let best, bestArea > 0 { return best }
        return NSScreen.main ?? screens[0]
    }

    static func fallbackBounds() -> CGRect {
        NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
    }

    static func clamp(_ rect: CGRect, minSize: CGSize = FrameGeometry.minSize) -> CGRect {
        let bounds = screen(for: rect).visibleFrame
        let minW = min(minSize.width, bounds.width)
        let minH = min(minSize.height, bounds.height)
        var w = min(max(rect.width.rounded(), minW), bounds.width)
        var h = min(max(rect.height.rounded(), minH), bounds.height)
        w = min(w, bounds.width)
        h = min(h, bounds.height)
        let maxX = bounds.maxX - w
        let maxY = bounds.maxY - h
        let x = min(max(rect.minX.rounded(), bounds.minX), max(bounds.minX, maxX))
        let y = min(max(rect.minY.rounded(), bounds.minY), max(bounds.minY, maxY))
        return CGRect(x: x, y: y, width: w.rounded(), height: h.rounded())
    }

    static func defaultRegion() -> CGRect {
        let b = fallbackBounds()
        let w = min(760, max(260, b.width - 80))
        let h = min(440, max(160, b.height - 260))
        let x = b.midX - w / 2
        let y = b.midY - h / 2 - 10
        return clamp(CGRect(x: x, y: y, width: w, height: h))
    }

    /// 以某个起点区域按拖拽位移缩放（用于边框与角点拖拽）。
    static func resizedRegion(from start: CGRect, handle: FrameHandle, delta: CGSize, minSize: CGSize = FrameGeometry.minSize) -> CGRect {
        let bounds = screen(for: start).visibleFrame
        let minW = min(minSize.width, bounds.width)
        let minH = min(minSize.height, bounds.height)
        var minX = start.minX
        var maxX = start.maxX
        var minY = start.minY
        var maxY = start.maxY

        if handle.movesLeft {
            minX = min(max(start.minX + delta.width, bounds.minX), maxX - minW)
        }
        if handle.movesRight {
            maxX = max(min(start.maxX + delta.width, bounds.maxX), minX + minW)
        }
        if handle.movesBottom {
            minY = min(max(start.minY + delta.height, bounds.minY), maxY - minH)
        }
        if handle.movesTop {
            maxY = max(min(start.maxY + delta.height, bounds.maxY), minY + minH)
        }
        return CGRect(x: minX.rounded(), y: minY.rounded(), width: max(1, (maxX - minX).rounded()), height: max(1, (maxY - minY).rounded()))
    }
}

enum FrameHandle: CaseIterable {
    case top
    case bottom
    case left
    case right
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight

    var movesLeft: Bool { self == .left || self == .topLeft || self == .bottomLeft }
    var movesRight: Bool { self == .right || self == .topRight || self == .bottomRight }
    var movesTop: Bool { self == .top || self == .topLeft || self == .topRight }
    var movesBottom: Bool { self == .bottom || self == .bottomLeft || self == .bottomRight }
    var isCorner: Bool { self == .topLeft || self == .topRight || self == .bottomLeft || self == .bottomRight }

    var cursor: NSCursor {
        switch self {
        case .left, .right: return .resizeLeftRight
        case .top, .bottom: return .resizeUpDown
        case .topLeft, .topRight, .bottomLeft, .bottomRight: return .crosshair
        }
    }
}
