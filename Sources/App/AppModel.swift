import Foundation
import AppKit
import SwiftUI
import Combine

extension Notification.Name {
    static let saOpenSettings = Notification.Name("sa.openSettings")
    static let saOpenHistory = Notification.Name("sa.openHistory")
    static let saOpenWelcome = Notification.Name("sa.openWelcome")
    static let saShowAnswerPanel = Notification.Name("sa.showAnswerPanel")
    static let saHideAnswerPanel = Notification.Name("sa.hideAnswerPanel")
    static let saHideHistory = Notification.Name("sa.hideHistory")
    static let saCloseWelcome = Notification.Name("sa.closeWelcome")
    static let saToggleAnswerPanelSize = Notification.Name("sa.toggleAnswerPanelSize")
}

/// 应用唯一的可观察状态中心：配置、会话、历史、自动识别都在这里。
@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    static let defaultBaseURL = "https://api.deepseek.com"
    static let defaultModel = "deepseek-flash"
    static let defaultSystemPrompt = "你是一位严谨、细致的解题助手。请基于截图和文字中可见的信息作答，不要编造题目或条件；如果内容看不清或不完整，请明确指出。涉及数学公式时使用 LaTeX，排版清晰易读。"
    static let allowedIntervals: [Double] = [1, 2, 3, 5, 10, 15, 30]
    static let maxHistoryCount = 40

    // MARK: 测试 / 存储

    let testMode: Bool
    private let defaults: UserDefaults
    private let store: HistoryStore
    private let client = DeepSeekClient()
    private var cancellables = Set<AnyCancellable>()

    // MARK: 配置（自动记忆）

    @Published var apiKey: String = "" {
        didSet {
            // 实际写本机凭据文件由防抖订阅完成，避免每输入一个字符就写一次
            connectionTestResult = nil
        }
    }
    @Published var baseURL: String = AppModel.defaultBaseURL {
        didSet {
            persistSetting("baseURL", baseURL)
            connectionTestResult = nil
        }
    }
    @Published var model: String = AppModel.defaultModel {
        didSet {
            persistSetting("model", model)
            connectionTestResult = nil
        }
    }
    @Published var sendImages: Bool = true { didSet { persistSetting("sendImages", sendImages) } }
    @Published var answerMode: AnswerMode = .smart { didSet { persistSetting("answerMode", answerMode.rawValue) } }
    @Published var thinking: ThinkingLevel = .low { didSet { persistSetting("thinking", thinking.rawValue) } }
    @Published var systemPrompt: String = AppModel.defaultSystemPrompt { didSet { persistSetting("systemPrompt", systemPrompt) } }
    @Published var customPrompt: String = AnswerMode.defaultCustomPrompt { didSet { persistSetting("customPrompt", customPrompt) } }
    @Published var maxTokens: Int = 4096 { didSet { persistSetting("maxTokens", maxTokens) } }
    @Published var autoInterval: Double = 2.0 {
        didSet {
            persistSetting("autoInterval", autoInterval)
            if autoWatch { startAutoTimer() }
        }
    }
    @Published var autoSensitivity: ChangeSensitivity = .standard { didSet { persistSetting("autoSensitivity", autoSensitivity.rawValue) } }
    @Published var accentTheme: AccentTheme = .aurora { didSet { persistSetting("accentTheme", accentTheme.rawValue) } }
    @Published var borderWidth: Double = 3.0 { didSet { persistSetting("borderWidth", borderWidth) } }
    @Published var frameVisible: Bool = true { didSet { persistSetting("frameVisible", frameVisible) } }
    @Published var hasSeenWelcome: Bool = false { didSet { persistSetting("hasSeenWelcome", hasSeenWelcome) } }

    // MARK: 运行状态

    @Published var region: CGRect = .zero
    @Published var phase: AnswerPhase = .idle
    @Published var failure: AnswerFailure?
    @Published var turns: [ConversationTurn] = []
    @Published var ocrText: String = ""
    @Published var lastLatency: Double?
    @Published var viewingHistory: Bool = false
    @Published var activeEntryID: UUID?
    @Published var history: [HistoryEntry] = []
    @Published private(set) var autoWatch: Bool = false
    @Published var answerPanelExpanded: Bool = false
    @Published var credentialNotice: String?
    @Published var loginItemEnabled: Bool = false
    @Published var loginItemNotice: String?
    @Published var isUpdatingLoginItem: Bool = false
    @Published var isTestingConnection: Bool = false
    @Published var connectionTestResult: ConnectionTestResult?

    struct ConnectionTestResult: Equatable {
        let success: Bool
        let message: String
    }

    // MARK: 内部

    private var answerTask: Task<Void, Never>?
    private var autoTimer: Timer?
    private var autoInFlight = false
    private var lastAutoSignature: [Double]?
    private var autoBaselineOnly = false
    private var generation = 0
    private var activeConversation: ActiveConversation?
    private var lastSavedKey = ""

    // MARK: 初始化

    init() {
        let env = ProcessInfo.processInfo.environment
        let isTest = env["SA_TEST_MODE"] == "1"
        testMode = isTest

        let defaultsStore: UserDefaults
        let historyStore: HistoryStore
        if isTest {
            let suite = "com.local.screenanswer.test"
            defaultsStore = UserDefaults(suiteName: suite) ?? .standard
            defaultsStore.removePersistentDomain(forName: suite)
            if let dir = env["SA_DATA_DIR"], !dir.isEmpty {
                historyStore = HistoryStore(baseDirectory: URL(fileURLWithPath: dir, isDirectory: true))
            } else {
                let tmp = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
                    .appendingPathComponent("ScreenAnswerTestData-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
                historyStore = HistoryStore(baseDirectory: tmp)
            }
        } else {
            defaultsStore = .standard
            historyStore = HistoryStore()
        }
        defaults = defaultsStore
        store = historyStore

        // ---- 读取配置 ----
        if isTest {
            apiKey = env["SA_API_KEY"] ?? "test-key"
            baseURL = env["SA_API_BASE"] ?? Self.defaultBaseURL
            model = env["SA_MODEL"] ?? Self.defaultModel
        } else {
            apiKey = LocalCredentialStore.read() ?? ""
            baseURL = defaultsStore.string(forKey: "baseURL") ?? Self.defaultBaseURL
            model = defaultsStore.string(forKey: "model") ?? Self.defaultModel
        }

        if isTest, let raw = env["SA_SEND_IMAGES"] {
            sendImages = !(raw == "0" || raw.lowercased() == "false")
        } else if defaultsStore.object(forKey: "sendImages") != nil {
            sendImages = defaultsStore.bool(forKey: "sendImages")
        } else {
            sendImages = true
        }

        let modeRaw: String
        if isTest, let raw = env["SA_MODE"] { modeRaw = raw }
        else { modeRaw = defaultsStore.string(forKey: "answerMode") ?? AnswerMode.smart.rawValue }
        answerMode = AnswerMode(rawValue: modeRaw) ?? .smart

        let thinkingRaw: String
        if isTest, let raw = env["SA_THINKING"] { thinkingRaw = raw }
        else { thinkingRaw = defaultsStore.string(forKey: "thinking") ?? ThinkingLevel.low.rawValue }
        thinking = ThinkingLevel(rawValue: thinkingRaw) ?? .low

        systemPrompt = defaultsStore.string(forKey: "systemPrompt") ?? Self.defaultSystemPrompt
        customPrompt = defaultsStore.string(forKey: "customPrompt") ?? AnswerMode.defaultCustomPrompt
        if let tokens = defaultsStore.object(forKey: "maxTokens") as? Int, tokens > 0 {
            maxTokens = min(max(tokens, 256), 32768)
        } else {
            maxTokens = 4096
        }

        let interval: Double
        if isTest, let raw = env["SA_AUTO_INTERVAL"], let value = Double(raw) { interval = value }
        else if let value = defaultsStore.object(forKey: "autoInterval") as? Double { interval = value }
        else { interval = 2.0 }
        autoInterval = Self.allowedIntervals.contains(interval) ? interval : 2.0

        let sensitivityRaw: String
        if isTest, let raw = env["SA_SENSITIVITY"] { sensitivityRaw = raw }
        else { sensitivityRaw = defaultsStore.string(forKey: "autoSensitivity") ?? ChangeSensitivity.standard.rawValue }
        autoSensitivity = ChangeSensitivity(rawValue: sensitivityRaw) ?? .standard

        let accentRaw: String
        if isTest, let raw = env["SA_ACCENT"] { accentRaw = raw }
        else { accentRaw = defaultsStore.string(forKey: "accentTheme") ?? AccentTheme.aurora.rawValue }
        accentTheme = AccentTheme(rawValue: accentRaw) ?? .aurora

        if defaultsStore.object(forKey: "borderWidth") != nil {
            borderWidth = min(max(defaultsStore.double(forKey: "borderWidth"), 2.0), 6.0)
        } else if isTest, let raw = env["SA_BORDER_WIDTH"], let value = Double(raw) {
            borderWidth = min(max(value, 2.0), 6.0)
        } else {
            borderWidth = 3.0
        }

        if isTest {
            frameVisible = env["SA_FRAME_VISIBLE"] != "0"
            hasSeenWelcome = env["SA_SHOW_WELCOME"] != "1"
        } else {
            frameVisible = defaultsStore.object(forKey: "frameVisible") == nil ? true : defaultsStore.bool(forKey: "frameVisible")
            hasSeenWelcome = defaultsStore.bool(forKey: "hasSeenWelcome")
        }

        // ---- 识别框位置 ----
        var loadedRect: CGRect?
        if isTest, let rawRect = Self.parseTestFrame(env: env) {
            loadedRect = rawRect
        } else if !isTest,
                  let x = defaultsStore.object(forKey: "frameX") as? Double,
                  let y = defaultsStore.object(forKey: "frameY") as? Double,
                  let w = defaultsStore.object(forKey: "frameW") as? Double,
                  let h = defaultsStore.object(forKey: "frameH") as? Double,
                  w >= 40, h >= 40 {
            loadedRect = CGRect(x: x, y: y, width: w, height: h)
        }
        region = FrameGeometry.clamp(loadedRect ?? FrameGeometry.defaultRegion())
        // 为了读取窗口尺寸，NSScreen 需要 AppKit 已初始化；此时 NSApplication 已存在。
        history = historyStore.loadEntries()
        lastSavedKey = isTest ? "" : (apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
        observeAPIKey()
    }

    private static func parseTestFrame(env: [String: String]) -> CGRect? {
        guard let x = env["SA_FRAME_X"].flatMap(Double.init),
              let y = env["SA_FRAME_Y"].flatMap(Double.init),
              let w = env["SA_FRAME_W"].flatMap(Double.init),
              let h = env["SA_FRAME_H"].flatMap(Double.init) else { return nil }
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func observeAPIKey() {
        guard !testMode else { return }
        $apiKey
            .dropFirst()
            .debounce(for: .milliseconds(450), scheduler: RunLoop.main)
            .sink { [weak self] key in
                Task { @MainActor [weak self] in
                    self?.saveAPIKeyNow(key)
                }
            }
            .store(in: &cancellables)
    }

    // MARK: 配置持久化

    private func persistSetting(_ key: String, _ value: Any) {
        guard !testMode else { return }
        defaults.set(value, forKey: key)
    }

    private func debugLog(_ message: @autoclosure () -> String) {
        guard ProcessInfo.processInfo.environment["SA_DEBUG_LOG"] == "1" else { return }
        print("[ScreenAnswer] " + message())
        fflush(stdout)
    }

    func saveAPIKeyNow(_ raw: String = "") {
        guard !testMode else { return }
        let key = (raw.isEmpty ? apiKey : raw).trimmingCharacters(in: .whitespacesAndNewlines)
        if key.isEmpty {
            if !lastSavedKey.isEmpty {
                _ = LocalCredentialStore.delete()
                lastSavedKey = ""
            }
            credentialNotice = nil
            return
        }
        if key == lastSavedKey {
            credentialNotice = nil
            return
        }
        if LocalCredentialStore.save(key) {
            lastSavedKey = key
            credentialNotice = nil
        } else {
            credentialNotice = "无法写入本机应用数据目录：本次填写仍可使用，但重启后可能需要重新输入。"
        }
    }

    func flushPendingAPIKey() {
        saveAPIKeyNow(apiKey)
    }

    // MARK: 当前提示词

    func currentInstruction() -> String {
        switch answerMode {
        case .custom:
            let custom = customPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
            return custom.isEmpty ? AnswerMode.defaultCustomPrompt : custom
        default:
            return answerMode.instruction
        }
    }

    var hasAPIKey: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var canFollowUp: Bool {
        guard let conv = activeConversation, !phase.isBusy else { return false }
        return conv.hasAnyAnswer
    }

    /// 只要当前会话已有一条回答（即使正在生成下一条），就允许在输入框里提前输入追问。
    var followUpFieldEnabled: Bool {
        activeConversation?.hasAnyAnswer ?? false
    }

    var lastAnswerText: String {
        turns.last(where: { $0.hasAnswer })?.answer ?? ""
    }

    var exportText: String {
        var parts: [String] = []
        for (index, turn) in turns.enumerated() {
            if index == 0 {
                if turn.hasAnswer { parts.append(turn.answer) }
            } else if let q = turn.userText, turn.hasAnswer {
                parts.append("【追问】\(q)\n\n\(turn.answer)")
            }
        }
        return parts.joined(separator: "\n\n")
    }

    // MARK: 识别框

    func setRegion(_ rect: CGRect) {
        let clamped = FrameGeometry.clamp(rect)
        if autoWatch && clamped != region {
            lastAutoSignature = nil
            autoBaselineOnly = true
        }
        if clamped != region {
            region = clamped
        }
    }

    func persistRegion() {
        guard !testMode else { return }
        defaults.set(Double(region.minX), forKey: "frameX")
        defaults.set(Double(region.minY), forKey: "frameY")
        defaults.set(Double(region.width), forKey: "frameW")
        defaults.set(Double(region.height), forKey: "frameH")
    }

    func resetRegion() {
        setRegion(FrameGeometry.defaultRegion())
        persistRegion()
    }

    func setFrameVisible(_ visible: Bool) {
        if visible {
            if !frameVisible { frameVisible = true }
        } else {
            if autoWatch { setAutoWatch(false) }
            if frameVisible { frameVisible = false }
        }
    }

    func toggleFrameVisible() {
        setFrameVisible(!frameVisible)
    }

    // MARK: 自动识别

    func setAutoWatch(_ enabled: Bool) {
        guard autoWatch != enabled else { return }
        autoWatch = enabled
        debugLog("setAutoWatch -> \(enabled)")
        if enabled {
            if !frameVisible { frameVisible = true }
            lastAutoSignature = nil
            autoBaselineOnly = false
            startAutoTimer()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                Task { @MainActor in self?.autoTick() }
            }
        } else {
            stopAutoTimer()
        }
    }

    func toggleAutoWatch() {
        setAutoWatch(!autoWatch)
    }

    /// 工具栏上的快捷开关：在「极速（关闭思考）」与「思考 · 低」之间切换。
    func toggleThinkingQuick() {
        thinking = thinking.isEnabled ? .off : .low
    }

    private func startAutoTimer() {
        stopAutoTimer()
        let interval = max(0.5, autoInterval)
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.autoTick()
            }
        }
        timer.tolerance = min(0.2, interval * 0.15)
        RunLoop.main.add(timer, forMode: .common)
        autoTimer = timer
        debugLog("auto timer started interval=\(interval)")
    }

    private func stopAutoTimer() {
        autoTimer?.invalidate()
        autoTimer = nil
    }

    private func autoTick() {
        guard autoWatch else { return }
        guard !autoInFlight else { debugLog("autoTick skipped: capture in flight"); return }
        guard !phase.isBusy else { debugLog("autoTick skipped: busy \(phase)"); return }
        guard region.width >= 8, region.height >= 8 else { return }
        autoInFlight = true
        debugLog("autoTick start")
        let targetRect = region
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.autoInFlight = false }
            do {
                let image = try await ScreenCaptureService.capture(region: targetRect)
                guard self.autoWatch, self.region == targetRect, !self.phase.isBusy else { return }
                let signature = ImageSignature.compute(from: image)
                if let previous = self.lastAutoSignature {
                    let diff = ImageSignature.difference(previous, signature)
                    self.debugLog(String(format: "autoTick diff=%.4f threshold=%.4f baselineOnly=%@", diff, self.autoSensitivity.threshold, self.autoBaselineOnly ? "true" : "false"))
                    if diff > self.autoSensitivity.threshold {
                        self.lastAutoSignature = signature
                        if self.autoBaselineOnly {
                            self.autoBaselineOnly = false
                            return
                        }
                        self.captureAndAnswer(prefetched: image)
                    }
                } else {
                    self.debugLog("autoTick baseline captured")
                    self.lastAutoSignature = signature
                    if self.autoBaselineOnly {
                        self.autoBaselineOnly = false
                    } else {
                        self.captureAndAnswer(prefetched: image)
                    }
                }
            } catch let error as ScreenCaptureError {
                if case .permissionDenied = error {
                    self.setAutoWatch(false)
                    self.failure = .screenPermission()
                    self.phase = .failed
                    self.postShowPanel()
                }
            } catch {
                // 自动识别时的瞬时截屏失败（例如显示器休眠）不打扰用户，下个周期再试。
            }
        }
    }

    // MARK: 主流程

    private func postShowPanel() {
        NotificationCenter.default.post(name: .saShowAnswerPanel, object: nil)
    }

    func triggerCapture() {
        if phase.isBusy {
            stopGeneration()
        } else {
            captureAndAnswer()
        }
    }

    func captureAndAnswer(prefetched: CGImage? = nil) {
        generation += 1
        let gen = generation
        answerTask?.cancel()
        answerTask = nil
        failure = nil
        viewingHistory = false
        activeConversation = nil
        turns = []
        ocrText = ""
        lastLatency = nil
        if !frameVisible { frameVisible = true }
        phase = .capturing
        postShowPanel()

        let targetRect = region
        answerTask = Task { @MainActor [weak self] in
            guard let self, self.generation == gen else { return }
            defer {
                if self.generation == gen { self.answerTask = nil }
            }
            let started = Date()
            do {
                let image: CGImage
                if let prefetched {
                    image = prefetched
                } else {
                    image = try await ScreenCaptureService.capture(region: targetRect)
                }
                guard self.generation == gen else { return }

                if self.autoWatch {
                    self.lastAutoSignature = ImageSignature.compute(from: image)
                    self.autoBaselineOnly = false
                }

                let jpeg = ImageUtils.jpegData(from: image, maxPixelSize: 2000, quality: 0.9)
                let instruction = self.currentInstruction()
                let sendsImage = self.sendImages && jpeg != nil
                let conversation = ActiveConversation(
                    mode: self.answerMode,
                    model: self.model.trimmingCharacters(in: .whitespacesAndNewlines),
                    baseInstruction: instruction,
                    sentImage: sendsImage,
                    imageData: jpeg,
                    turns: [ConversationTurn(userText: nil)]
                )
                self.activeConversation = conversation
                self.activeEntryID = conversation.id
                self.turns = conversation.turns
                self.ocrText = ""

                // 本地 OCR 在后台并行完成：视觉模式不等待它，文字模式则先等 OCR 结果。
                let ocrTask = Task<OCRResult, Never> { [weak self] in
                    let result = await OCRService.recognize(image)
                    if let self {
                        self.applyOCR(result, to: conversation, generation: gen)
                    }
                    return result
                }

                if sendsImage {
                    let base64 = jpeg?.base64EncodedString()
                    _ = ocrTask
                    try await self.streamInto(conversation: conversation, generation: gen, imageBase64: base64)
                } else {
                    self.phase = .recognizing
                    let ocr = await ocrTask.value
                    guard self.generation == gen else { return }
                    if ocr.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        self.activeConversation = nil
                        self.activeEntryID = nil
                        self.turns = []
                        self.ocrText = ""
                        self.failure = AnswerFailure(
                            kind: .config,
                            title: "本地 OCR 没有识别到文字",
                            message: "当前只使用本地 OCR。请确认识别框内有清晰文字，或在设置中开启「发送截图给 DeepSeek 视觉模型」。"
                        )
                        self.phase = .failed
                        return
                    }
                    try await self.streamInto(conversation: conversation, generation: gen, imageBase64: nil)
                }
                guard self.generation == gen else { return }

                self.phase = .done
                self.lastLatency = Date().timeIntervalSince(started)
                conversation.updatedAt = Date()
                self.persist(conversation)
            } catch {
                guard self.generation == gen else { return }
                if Self.isCancellation(error) { return }
                self.handleFailure(error)
            }
        }
    }

    /// 把当前会话通过 DeepSeek 流式请求补全；调用前 conversation.turns 最后一项应是待回答的占位。
    private func streamInto(
        conversation: ActiveConversation,
        generation gen: Int,
        imageBase64: String?
    ) async throws {
        guard self.generation == gen else { return }
        let index = conversation.turns.count - 1
        guard index >= 0 else { return }

        let messages = DeepSeekRequestBuilder.messages(
            systemPrompt: systemPrompt,
            baseInstruction: conversation.baseInstruction,
            turns: conversation.turns,
            ocrText: conversation.ocrText,
            imageBase64: imageBase64
        )
        phase = thinking.isEnabled ? .thinking : .answering
        let result = try await client.streamChat(
            baseURL: baseURL,
            apiKey: apiKey,
            model: model.trimmingCharacters(in: .whitespacesAndNewlines),
            messages: messages,
            thinking: thinking,
            maxTokens: maxTokens,
            onAnswer: { [weak self] delta in
                guard let self, self.generation == gen else { return }
                self.appendDelta(answer: delta, to: conversation, index: index)
            },
            onReasoning: { [weak self] delta in
                guard let self, self.generation == gen else { return }
                self.appendDelta(reasoning: delta, to: conversation, index: index)
            }
        )
        guard self.generation == gen else { return }

        if index < conversation.turns.count {
            conversation.turns[index].answer = result.answer
            if !result.reasoning.isEmpty { conversation.turns[index].reasoning = result.reasoning }
            self.turns = conversation.turns
        }
    }

    private func appendDelta(answer: String? = nil, reasoning: String? = nil, to conversation: ActiveConversation, index: Int) {
        guard index >= 0, index < conversation.turns.count else { return }
        if let answer {
            conversation.turns[index].answer += answer
            if phase == .thinking { phase = .answering }
        }
        if let reasoning {
            conversation.turns[index].reasoning += reasoning
        }
        turns = conversation.turns
    }

    func sendFollowUp(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !phase.isBusy, let conversation = activeConversation else { return }
        // 之前失败留下过空占位：先移除，避免出现重复追问
        if let last = conversation.turns.last, last.userText != nil, !last.hasAnswer {
            conversation.turns.removeLast()
        }
        guard conversation.hasAnyAnswer else { return }

        generation += 1
        let gen = generation
        answerTask?.cancel()
        answerTask = nil
        failure = nil
        viewingHistory = false
        conversation.model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        conversation.turns.append(ConversationTurn(userText: text, answer: "", reasoning: ""))
        turns = conversation.turns
        ocrText = conversation.ocrText
        let started = Date()
        postShowPanel()

        answerTask = Task { @MainActor [weak self] in
            guard let self, self.generation == gen else { return }
            defer {
                if self.generation == gen { self.answerTask = nil }
            }
            do {
                let base64: String? = conversation.sentImage ? conversation.imageData?.base64EncodedString() : nil
                if conversation.sentImage && base64 == nil { conversation.sentImage = false }
                try await self.streamInto(conversation: conversation, generation: gen, imageBase64: base64)
                guard self.generation == gen else { return }
                self.phase = .done
                self.lastLatency = Date().timeIntervalSince(started)
                conversation.updatedAt = Date()
                self.persist(conversation)
            } catch {
                guard self.generation == gen else { return }
                if Self.isCancellation(error) { return }
                self.handleFailure(error)
            }
        }
    }

    func stopGeneration() {
        guard phase.isBusy else { return }
        generation += 1
        answerTask?.cancel()
        answerTask = nil
        if let conversation = activeConversation {
            if let last = conversation.turns.last, last.userText != nil, !last.hasAnswer {
                conversation.turns.removeLast()
            }
            turns = conversation.turns
            if conversation.hasAnyAnswer {
                conversation.updatedAt = Date()
                phase = .stopped
                persist(conversation)
            } else {
                phase = .stopped
            }
        } else {
            phase = .idle
        }
    }

    func retryLast() {
        guard !phase.isBusy else { return }
        failure = nil
        if let conversation = activeConversation,
           conversation.hasAnyAnswer,
           let last = conversation.turns.last,
           let followUp = last.userText,
           !last.hasAnswer {
            conversation.turns.removeLast()
            turns = conversation.turns
            sendFollowUp(followUp)
        } else {
            captureAndAnswer()
        }
    }

    /// 本地 OCR 完成后补全会话文字（视觉模式下不阻塞回答流程）。
    private func applyOCR(_ result: OCRResult, to conversation: ActiveConversation, generation gen: Int) {
        guard self.generation == gen else { return }
        let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        guard conversation.ocrText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        conversation.ocrText = result.text
        if activeConversation === conversation, ocrText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            ocrText = result.text
        }
        // 如果回答已经先完成并写入历史，补写历史条目的 OCR 文本。
        if let index = history.firstIndex(where: { $0.id == conversation.id }) {
            history[index].ocrText = result.text
            store.saveEntries(history)
        }
    }

    private func handleFailure(_ error: Error) {
        failure = Self.mapFailure(error)
        phase = .failed
    }

    private static func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let urlError = error as? URLError, urlError.code == .cancelled { return true }
        return false
    }

    // MARK: 历史记录

    private func persist(_ conversation: ActiveConversation) {
        guard let first = conversation.turns.first, first.hasAnswer else { return }
        let cutoff = conversation.turns.lastIndex(where: { $0.hasAnswer }).map { $0 + 1 } ?? 0
        let saveTurns = Array(conversation.turns.prefix(cutoff))
        guard !saveTurns.isEmpty else { return }

        // 截图文件不存在时补写（例如历史被清空后仍在当前会话里追问）
        if conversation.imageFile == nil || !FileManager.default.fileExists(atPath: store.imageURL(named: conversation.imageFile!).path) {
            if let data = conversation.imageData {
                conversation.imageFile = store.writeImage(data, id: conversation.id)
            } else {
                conversation.imageFile = nil
            }
        }

        var entry = conversation.makeHistoryEntry()
        entry.turns = saveTurns
        entry.imageFile = conversation.imageFile
        history.removeAll { $0.id == entry.id }
        history.insert(entry, at: 0)
        history.sort { $0.updatedAt > $1.updatedAt }
        while history.count > Self.maxHistoryCount {
            let removed = history.removeLast()
            if let file = removed.imageFile { store.deleteImage(named: file) }
        }
        store.saveEntries(history)
    }

    func loadHistoryEntry(_ entry: HistoryEntry) {
        generation += 1
        answerTask?.cancel()
        answerTask = nil
        failure = nil
        let validTurns = entry.turns.filter { $0.hasAnswer }
        guard !validTurns.isEmpty else { return }

        var imageData: Data?
        if let file = entry.imageFile {
            imageData = store.loadImageData(named: file)
        }
        let canSendImage = entry.sentImage && imageData != nil
        let conversation = ActiveConversation(
            id: entry.id,
            createdAt: entry.createdAt,
            updatedAt: entry.updatedAt,
            ocrText: entry.ocrText,
            mode: entry.mode,
            model: entry.model,
            baseInstruction: entry.baseInstruction,
            sentImage: canSendImage,
            imageData: imageData,
            imageFile: entry.imageFile,
            turns: validTurns
        )
        activeConversation = conversation
        activeEntryID = entry.id
        turns = validTurns
        ocrText = entry.ocrText
        viewingHistory = true
        phase = .done
        lastLatency = nil
        postShowPanel()
    }

    func deleteHistoryEntry(_ entry: HistoryEntry) {
        history.removeAll { $0.id == entry.id }
        if let file = entry.imageFile { store.deleteImage(named: file) }
        store.saveEntries(history)
    }

    func clearHistory() {
        for entry in history {
            if let file = entry.imageFile { store.deleteImage(named: file) }
        }
        store.removeAllImages()
        history = []
        store.saveEntries([])
    }

    func revealHistoryFolder() {
        NSWorkspace.shared.activateFileViewerSelecting([store.baseDirectory])
    }

    func historyImageURL(named filename: String) -> URL {
        store.imageURL(named: filename)
    }

    // MARK: 连接测试与登录项

    func testConnection() async {
        isTestingConnection = true
        connectionTestResult = nil
        defer { isTestingConnection = false }
        do {
            _ = try await client.testConnection(baseURL: baseURL, apiKey: apiKey, model: model)
            connectionTestResult = ConnectionTestResult(success: true, message: "连接成功，API Key 与模型均可用。")
        } catch {
            let failure = Self.mapFailure(error)
            let detail = failure.detail.map { "（\($0)）" } ?? ""
            connectionTestResult = ConnectionTestResult(success: false, message: failure.title + "：" + failure.message + detail)
        }
    }

    func refreshLoginItemStatus() {
        loginItemEnabled = LoginItemManager.isEnabled
        loginItemNotice = nil
    }

    func setLoginItem(_ enabled: Bool) {
        guard !testMode else {
            loginItemNotice = "测试模式下不修改登录项。"
            loginItemEnabled = LoginItemManager.isEnabled
            return
        }
        isUpdatingLoginItem = true
        defer { isUpdatingLoginItem = false }
        do {
            try LoginItemManager.setEnabled(enabled)
            refreshLoginItemStatus()
            if enabled && LoginItemManager.statusDescription != "已开启" {
                loginItemNotice = LoginItemManager.statusDescription
            }
        } catch {
            loginItemEnabled = LoginItemManager.isEnabled
            loginItemNotice = "设置登录项失败：\(error.localizedDescription)"
        }
    }

    // MARK: 错误文案

    static func mapFailure(_ error: Error) -> AnswerFailure {
        if let captureError = error as? ScreenCaptureError {
            switch captureError {
            case .permissionDenied:
                return .screenPermission()
            default:
                return AnswerFailure(kind: .other, title: "截取屏幕失败", message: captureError.localizedDescription)
            }
        }
        if let apiError = error as? DeepSeekError {
            switch apiError {
            case .missingAPIKey:
                return .noAPIKey()
            case .invalidBaseURL:
                return AnswerFailure(kind: .config, title: "API 地址无效", message: apiError.localizedDescription)
            case .http(let status, let message):
                let detail = (message?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : message
                switch status {
                case 401, 403:
                    return AnswerFailure(kind: .auth, title: "API Key 无效或无权限", message: "请检查设置中的 API Key 是否正确、是否已过期。", detail: detail)
                case 402:
                    return AnswerFailure(kind: .balance, title: "账户余额不足", message: "请前往 DeepSeek 开放平台充值后再试。", detail: detail)
                case 429:
                    return AnswerFailure(kind: .rateLimit, title: "请求过于频繁", message: "已触发限流或额度限制，请稍等片刻再试。", detail: detail)
                case 400, 404, 422:
                    return AnswerFailure(kind: .config, title: "请求被拒绝", message: "请检查模型名称、API 地址，以及当前模型是否支持图像输入。", detail: detail)
                case 500...599:
                    return AnswerFailure(kind: .server, title: "DeepSeek 服务暂时不可用", message: "服务器繁忙或暂时异常，请稍后重试。", detail: detail)
                default:
                    return AnswerFailure(kind: .other, title: "请求失败（HTTP \(status)）", message: "请稍后重试。", detail: detail)
                }
            case .network(let message):
                return AnswerFailure(kind: .network, title: "网络请求失败", message: message)
            case .emptyResponse:
                return AnswerFailure(kind: .server, title: "模型没有返回内容", message: "可以点击重试，或把思考强度切换到「思考 · 低」以上再试。")
            case .invalidResponse, .decoding:
                return AnswerFailure(kind: .other, title: "响应格式异常", message: apiError.localizedDescription)
            }
        }
        if let urlError = error as? URLError {
            let message: String
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                message = "网络连接已断开，请检查网络后重试。"
            case .timedOut:
                message = "请求超时，请检查网络后重试。"
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                message = "无法连接到 API 服务器，请检查网络或 API 地址。"
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid:
                message = "HTTPS 安全连接失败，请检查 API 地址与系统时间。"
            default:
                message = urlError.localizedDescription
            }
            return AnswerFailure(kind: .network, title: "网络请求失败", message: message)
        }
        return AnswerFailure(kind: .other, title: "出现错误", message: error.localizedDescription)
    }
}
