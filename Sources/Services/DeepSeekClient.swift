import Foundation

// MARK: - 错误

enum DeepSeekError: LocalizedError {
    case missingAPIKey
    case invalidBaseURL
    case invalidResponse
    case http(status: Int, message: String?)
    case network(String)
    case emptyResponse
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "还没有配置 DeepSeek API Key。"
        case .invalidBaseURL:
            return "API 地址无效。请填写 https://api.deepseek.com（本机调试可使用 http://127.0.0.1）。"
        case .invalidResponse:
            return "服务器返回了无法识别的响应。"
        case .http(let status, let message):
            if let message, !message.isEmpty { return "HTTP \(status)：\(message)" }
            return "HTTP \(status)"
        case .network(let message):
            return message
        case .emptyResponse:
            return "模型没有返回任何内容，请重试。"
        case .decoding(let message):
            return "解析模型响应失败：\(message)"
        }
    }
}

struct DeepSeekStreamResult {
    var answer: String
    var reasoning: String
}

// MARK: - 请求构造

enum DeepSeekEndpoint {
    /// 允许 https，以及本机回环地址的 http（用于本地调试 / 自建兼容服务）。
    static func chatURL(from baseURL: String) throws -> URL {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(),
              scheme == "https" || (scheme == "http" && ["127.0.0.1", "localhost", "::1"].contains(host))
        else { throw DeepSeekError.invalidBaseURL }

        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        if !path.hasSuffix("/chat/completions") {
            path += "/chat/completions"
        }
        components.path = path
        components.query = nil
        components.fragment = nil
        guard let url = components.url else { throw DeepSeekError.invalidBaseURL }
        return url
    }
}

enum DeepSeekRequestBuilder {
    /// 将一次会话拼装为 OpenAI 兼容的 messages。
    /// 首轮用户消息携带截图（若可用）或本地 OCR 文字；后续追问作为普通多轮消息追加。
    static func messages(
        systemPrompt: String,
        baseInstruction: String,
        turns: [ConversationTurn],
        ocrText: String,
        imageBase64: String?
    ) -> [[String: Any]] {
        var messages: [[String: Any]] = []
        let system = systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !system.isEmpty {
            messages.append(["role": "system", "content": system])
        }

        let useImage = imageBase64 != nil && !(imageBase64?.isEmpty ?? true)
        var firstUserText = baseInstruction
        if useImage, let imageBase64 {
            messages.append([
                "role": "user",
                "content": [
                    ["type": "text", "text": firstUserText],
                    ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(imageBase64)", "detail": "high"]]
                ]
            ])
        } else {
            let ocr = ocrText.trimmingCharacters(in: .whitespacesAndNewlines)
            let ocrBlock = ocr.isEmpty
                ? "（本地 OCR 没有识别到文字。请说明无法读取内容，不要编造题目。）"
                : ocr
            firstUserText += "\n\n以下是从截图中识别出的文字（本地 OCR 结果，可能存在少量识别误差）：\n" + ocrBlock
            messages.append(["role": "user", "content": firstUserText])
        }

        for (index, turn) in turns.enumerated() {
            if index == 0 {
                if turn.hasAnswer {
                    messages.append(["role": "assistant", "content": turn.answer])
                }
                continue
            }
            guard let userText = turn.userText?.trimmingCharacters(in: .whitespacesAndNewlines), !userText.isEmpty else { continue }
            messages.append(["role": "user", "content": userText])
            if turn.hasAnswer {
                messages.append(["role": "assistant", "content": turn.answer])
            }
        }
        return messages
    }
}

// MARK: - 客户端

/// DeepSeek Chat Completions（OpenAI 兼容）客户端，支持视觉输入与 SSE 流式输出。
@MainActor
final class DeepSeekClient {
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 120
        config.timeoutIntervalForResource = 900
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        config.httpAdditionalHeaders = ["Accept-Encoding": "identity"]
        session = URLSession(configuration: config)
    }

    private func makeRequest(
        baseURL: String,
        apiKey: String,
        body: [String: Any],
        timeout: TimeInterval
    ) throws -> URLRequest {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw DeepSeekError.missingAPIKey }
        let url = try DeepSeekEndpoint.chatURL(from: baseURL)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        return request
    }

    /// 发送一次流式对话请求。onAnswer / onReasoning 在主线程回调增量文本。
    func streamChat(
        baseURL: String,
        apiKey: String,
        model: String,
        messages: [[String: Any]],
        thinking: ThinkingLevel,
        maxTokens: Int,
        onAnswer: @escaping (String) -> Void,
        onReasoning: @escaping (String) -> Void
    ) async throws -> DeepSeekStreamResult {
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedModel.isEmpty else {
            throw DeepSeekError.http(status: 400, message: "模型名称不能为空")
        }
        var body: [String: Any] = [
            "model": trimmedModel,
            "messages": messages,
            "stream": true,
            "max_tokens": maxTokens
        ]
        if thinking.isEnabled {
            body["thinking"] = ["type": "enabled"]
            if let effort = thinking.effort { body["reasoning_effort"] = effort }
        } else {
            body["thinking"] = ["type": "disabled"]
            body["temperature"] = 0.2
        }

        let request = try makeRequest(baseURL: baseURL, apiKey: apiKey, body: body, timeout: 180)
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw DeepSeekError.invalidResponse }

        if !(200...299).contains(http.statusCode) {
            var data = Data()
            do {
                for try await byte in bytes {
                    data.append(byte)
                    if data.count >= 64 * 1024 { break }
                }
            } catch {
                // 读取错误详情失败时仍用状态码报错
            }
            let message = Self.parseErrorMessage(data)
            throw DeepSeekError.http(status: http.statusCode, message: message)
        }

        let contentType = (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
        if contentType.contains("text/event-stream") {
            return try await parseEventStream(bytes: bytes, onAnswer: onAnswer, onReasoning: onReasoning)
        }

        // 兼容非流式 JSON 响应（部分兼容服务会忽略 stream 参数）
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count > 16 * 1024 * 1024 { break }
        }
        let parsed = try Self.parseCompletionJSON(data)
        if !parsed.answer.isEmpty { onAnswer(parsed.answer) }
        if !parsed.reasoning.isEmpty { onReasoning(parsed.reasoning) }
        guard !parsed.answer.isEmpty else { throw DeepSeekError.emptyResponse }
        return parsed
    }

    private func parseEventStream(
        bytes: URLSession.AsyncBytes,
        onAnswer: (String) -> Void,
        onReasoning: (String) -> Void
    ) async throws -> DeepSeekStreamResult {
        var answer = ""
        var reasoning = ""
        for try await rawLine in bytes.lines {
            if Task.isCancelled { throw CancellationError() }
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespacesAndNewlines)
            if payload == "[DONE]" { break }
            if payload.isEmpty { continue }
            guard let data = payload.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

            if let error = object["error"] as? [String: Any] {
                let message = (error["message"] as? String) ?? "流式响应返回错误"
                throw DeepSeekError.http(status: 500, message: message)
            }
            guard let choices = object["choices"] as? [[String: Any]], let first = choices.first else { continue }
            if let delta = first["delta"] as? [String: Any] {
                if let r = delta["reasoning_content"] as? String, !r.isEmpty {
                    reasoning += r
                    onReasoning(r)
                }
                if let c = delta["content"] as? String, !c.isEmpty {
                    answer += c
                    onAnswer(c)
                }
            }
        }
        if answer.isEmpty && reasoning.isEmpty {
            throw DeepSeekError.emptyResponse
        }
        return DeepSeekStreamResult(answer: answer, reasoning: reasoning)
    }

    /// 轻量连接测试：不发送图片，只验证 Key、地址与模型名。
    func testConnection(baseURL: String, apiKey: String, model: String) async throws -> String {
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedModel.isEmpty else {
            throw DeepSeekError.http(status: 400, message: "模型名称不能为空")
        }
        let body: [String: Any] = [
            "model": trimmedModel,
            "messages": [["role": "user", "content": "请只回复四个字：连接成功"]],
            "stream": false,
            "max_tokens": 32,
            "thinking": ["type": "disabled"],
            "temperature": 0.0
        ]
        let request = try makeRequest(baseURL: baseURL, apiKey: apiKey, body: body, timeout: 30)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw DeepSeekError.invalidResponse }
        guard (200...299).contains(http.statusCode) else {
            throw DeepSeekError.http(status: http.statusCode, message: Self.parseErrorMessage(data))
        }
        let parsed = try Self.parseCompletionJSON(data)
        guard !parsed.answer.isEmpty else { throw DeepSeekError.emptyResponse }
        return parsed.answer.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func parseCompletionJSON(_ data: Data) throws -> DeepSeekStreamResult {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw DeepSeekError.decoding(String(text.prefix(200)))
        }
        if let error = object["error"] as? [String: Any] {
            let message = (error["message"] as? String) ?? "未知错误"
            throw DeepSeekError.http(status: 500, message: message)
        }
        guard let choices = object["choices"] as? [[String: Any]], let first = choices.first else {
            throw DeepSeekError.invalidResponse
        }
        let message = first["message"] as? [String: Any]
        let answer = (message?["content"] as? String) ?? ""
        let reasoning = (message?["reasoning_content"] as? String) ?? ""
        return DeepSeekStreamResult(answer: answer, reasoning: reasoning)
    }

    static func parseErrorMessage(_ data: Data) -> String? {
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let error = object["error"] as? [String: Any] {
                if let message = error["message"] as? String { return message }
                if let message = error["code"] as? String { return message }
            }
            if let message = object["message"] as? String { return message }
            if let detail = object["detail"] as? String { return detail }
        }
        let text = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if text.isEmpty { return nil }
        // 避免把整页 HTML 错误页塞进提示
        let collapsed = text.replacingOccurrences(of: "\n", with: " ")
        return String(collapsed.prefix(300))
    }
}
