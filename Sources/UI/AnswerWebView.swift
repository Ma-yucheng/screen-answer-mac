import SwiftUI
import WebKit
import AppKit

struct RenderPlaceholder: Equatable {
    var kind: String
    var title: String
    var subtitle: String = ""
    var showHints: Bool = false // 仅欢迎页使用

    static let welcome = RenderPlaceholder(kind: "welcome", title: "", subtitle: "", showHints: true)
}

struct RenderTurn: Equatable {
    var question: String?
    var answer: String
}

struct AnswerRenderPayload: Equatable {
    var turns: [RenderTurn]
    var placeholder: RenderPlaceholder
    var accentHex: String
    var accent2Hex: String
    var streaming: Bool
    var scrollTop: Bool = false
}

/// 用 WKWebView 渲染 Markdown + LaTeX 答案，全部脚本与字体均内置在应用包内。
struct AnswerWebView: NSViewRepresentable {
    let payload: AnswerRenderPayload

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // 纯本地渲染，不需要持久化任何网站数据；使用内存数据存储避免写入 ~/Library/WebKit。
        configuration.websiteDataStore = .nonPersistent()
        let handler = WeakScriptMessageHandler(delegate: context.coordinator)
        configuration.userContentController.add(handler, name: "saReady")
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsMagnification = false
        webView.setValue(false, forKey: "drawsBackground")
        if #available(macOS 12.0, *) {
            webView.underPageBackgroundColor = .clear
        }
        context.coordinator.webView = webView
        context.coordinator.loadBootstrap()
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.schedule(payload)
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        weak var webView: WKWebView?
        private var isReady = false
        private var pendingPayload: AnswerRenderPayload?
        private var lastPayload: AnswerRenderPayload?
        private var flushScheduled = false

        func loadBootstrap() {
            guard let url = Bundle.main.url(forResource: "bootstrap", withExtension: "html", subdirectory: "WebAssets") else {
                NSLog("[ScreenAnswer] 未找到内置的 WebAssets/bootstrap.html")
                return
            }
            webView?.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }

        func schedule(_ payload: AnswerRenderPayload) {
            pendingPayload = payload
            guard isReady else { return }
            scheduleFlushIfNeeded()
        }

        private func scheduleFlushIfNeeded() {
            guard !flushScheduled else { return }
            flushScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                self?.flushScheduled = false
                self?.flush()
            }
        }

        private func flush() {
            guard isReady, let payload = pendingPayload, payload != lastPayload else { return }
            lastPayload = payload
            send(payload)
        }

        private func send(_ payload: AnswerRenderPayload) {
            guard let webView else { return }
            let object: [String: Any] = [
                "accent": payload.accentHex,
                "accent2": payload.accent2Hex,
                "streaming": payload.streaming,
                "scrollTop": payload.scrollTop,
                "turns": payload.turns.map { turn -> [String: Any] in
                    var dict: [String: Any] = ["answer": turn.answer]
                    if let question = turn.question { dict["question"] = question }
                    return dict
                },
                "placeholder": [
                    "kind": payload.placeholder.kind,
                    "title": payload.placeholder.title,
                    "subtitle": payload.placeholder.subtitle,
                    "showHints": payload.placeholder.showHints
                ]
            ]
            guard let data = try? JSONSerialization.data(withJSONObject: object, options: []),
                  var json = String(data: data, encoding: .utf8) else { return }
            json = json
                .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
                .replacingOccurrences(of: "\u{2029}", with: "\\u2029")
            webView.evaluateJavaScript("window.SA && window.SA.render(\(json));", completionHandler: nil)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "saReady" else { return }
            isReady = true
            flush()
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if navigationAction.navigationType == .linkActivated {
                if let url = navigationAction.request.url,
                   let scheme = url.scheme?.lowercased(),
                   ["http", "https", "mailto"].contains(scheme) {
                    NSWorkspace.shared.open(url)
                }
                decisionHandler(.cancel)
                return
            }
            if let url = navigationAction.request.url, url.isFileURL {
                let allowed = Bundle.main.url(forResource: "bootstrap", withExtension: "html", subdirectory: "WebAssets")
                if let allowed, url.standardizedFileURL == allowed.standardizedFileURL {
                    decisionHandler(.allow)
                    return
                }
            }
            decisionHandler(.cancel)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url, let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) {
                NSWorkspace.shared.open(url)
            }
            return nil
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            NSLog("[ScreenAnswer] WebView 加载失败: \(error.localizedDescription)")
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            NSLog("[ScreenAnswer] WebView 资源加载失败: \(error.localizedDescription)")
        }
    }
}

/// 避免 WKUserContentController 强引用 Coordinator 造成循环引用。
final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}
