import Foundation
import JavaScriptCore

@objc protocol LxBridgeExport: JSExport {
    func request(_ url: String, _ optionsJSON: String, _ callbackID: String)
    func resolve(_ requestID: String, _ payload: String)
    func reject(_ requestID: String, _ message: String)
    func log(_ text: String)
}

final class LxBridge: NSObject, LxBridgeExport {
    weak var engine: LxScriptEngine?

    func request(_ url: String, _ optionsJSON: String, _ callbackID: String) {
        engine?.performRequest(url: url, optionsJSON: optionsJSON, callbackID: callbackID)
    }

    func resolve(_ requestID: String, _ payload: String) {
        engine?.finish(requestID: requestID, payload: payload, errorText: nil)
    }

    func reject(_ requestID: String, _ message: String) {
        engine?.finish(requestID: requestID, payload: nil, errorText: message)
    }

    func log(_ text: String) {
        print("[音源] " + text)
    }
}

/// 在 JavaScriptCore 里跑洛雪音源脚本。
/// 约定：所有方法都在主线程调用（SwiftUI 的 .task 里天然是主线程）。
final class LxScriptEngine {
    private var ctx: JSContext?
    private let bridge = LxBridge()
    private var continuations: [String: CheckedContinuation<Any, Error>] = [:]
    private var timer: Timer?
    private var seq = 0

    private(set) var isReady = false
    private(set) var supportedSources: [PlatformOption] = []
    private(set) var scriptName = ""

    init() {
        bridge.engine = self
    }

    deinit {
        timer?.invalidate()
    }

    // MARK: - 加载脚本

    func load(script: String, name: String) throws {
        reset()
        scriptName = name

        guard let context = JSContext() else {
            throw LxError.message("JavaScriptCore 初始化失败")
        }
        ctx = context
        context.exceptionHandler = { _, exception in
            if let exception = exception {
                print("[JS 异常] " + exception.toString())
            }
        }
        context.setObject(bridge, forKeyedSubscript: "__native" as NSString)

        guard let preloadPath = Bundle.main.path(forResource: "preload", ofType: "js"),
              let preload = try? String(contentsOfFile: preloadPath, encoding: .utf8) else {
            throw LxError.message("缺少 preload.js，检查 Resources 是否打进包里")
        }
        context.evaluateScript(preload)
        context.evaluateScript(script)

        if let exception = context.exception {
            ctx = nil
            throw LxError.message("脚本执行出错：" + exception.toString())
        }

        startTimer()
        parseInited()
    }

    private func parseInited() {
        guard let ctx = ctx else {
            isReady = false
            return
        }
        let json = ctx.evaluateScript("JSON.stringify(globalThis.__inited || null)")?.toString() ?? "null"
        guard json != "null", let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            isReady = false
            supportedSources = []
            return
        }
        let status = (object["status"] as? Bool) ?? false
        isReady = status
        if let sources = object["sources"] as? [String: Any] {
            supportedSources = sources.keys.sorted().map { key in
                let name = ((sources[key] as? [String: Any])?["name"] as? String) ?? key
                return PlatformOption(key: key, name: name)
            }
        } else {
            supportedSources = []
        }
    }

    func reset() {
        timer?.invalidate()
        timer = nil
        ctx = nil
        isReady = false
        supportedSources = []
        let pending = continuations
        continuations.removeAll()
        for (_, cont) in pending {
            cont.resume(throwing: LxError.message("音源已重置"))
        }
    }

    // MARK: - 调用脚本

    func call(action: String, source: String, info: [String: Any]) async throws -> Any {
        guard ctx != nil else {
            throw LxError.message("音源未加载")
        }
        let payload: [String: Any] = ["source": source, "action": action, "info": info]
        let payloadData = try JSONSerialization.data(withJSONObject: payload)
        let payloadJSON = String(data: payloadData, encoding: .utf8) ?? "{}"

        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Any, Error>) in
            let id = self.nextID()
            self.continuations[id] = cont
            let js = "__lxCall(" + self.jsLiteral(payloadJSON) + ", " + self.jsLiteral(id) + ")"
            if Thread.isMainThread {
                self.ctx?.evaluateScript(js)
            } else {
                DispatchQueue.main.async { self.ctx?.evaluateScript(js) }
            }
        }
    }

    // MARK: - 内部

    private func nextID() -> String {
        seq += 1
        return "call_" + String(seq)
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if Thread.isMainThread {
                self.ctx?.evaluateScript("__tick && __tick()")
            } else {
                DispatchQueue.main.async { self.ctx?.evaluateScript("__tick && __tick()") }
            }
        }
    }

    private func jsLiteral(_ text: String) -> String {
        var literal = "null"
        if let data = try? JSONSerialization.data(withJSONObject: [text]),
           var string = String(data: data, encoding: .utf8) {
            string.removeFirst()
            string.removeLast()
            literal = string
        }
        return literal
    }

    fileprivate func finish(requestID: String, payload: String?, errorText: String?) {
        DispatchQueue.main.async {
            guard let cont = self.continuations.removeValue(forKey: requestID) else { return }
            if let errorText = errorText {
                cont.resume(throwing: LxError.message(errorText))
                return
            }
            let json = payload ?? "null"
            var value: Any = NSNull()
            if let data = json.data(using: .utf8),
               let parsed = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) {
                value = parsed
            }
            cont.resume(returning: value)
        }
    }

    fileprivate func performRequest(url: String, optionsJSON: String, callbackID: String) {
        guard let requestURL = URL(string: url) else {
            deliverHTTP(callbackID, error: "URL 非法", body: nil)
            return
        }
        var request = URLRequest(url: requestURL)
        request.timeoutInterval = 20

        if let data = optionsJSON.data(using: .utf8),
           let options = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            if let method = options["method"] as? String {
                request.httpMethod = method.uppercased()
            }
            if let headers = options["headers"] as? [String: Any] {
                for (key, value) in headers {
                    request.setValue(String(describing: value), forHTTPHeaderField: key)
                }
            }
            if let body = options["body"] as? String {
                request.httpBody = body.data(using: .utf8)
            }
            if let timeout = options["timeout"] as? Double, timeout > 0 {
                request.timeoutInterval = timeout / 1000.0
            }
        }

        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                self.deliverHTTP(callbackID, error: error.localizedDescription, body: nil)
                return
            }
            let http = response as? HTTPURLResponse
            let bodyText = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            var headers: [String: String] = [:]
            http?.allHeaderFields.forEach { key, value in
                headers[String(describing: key)] = String(describing: value)
            }
            let payload: [String: Any] = [
                "statusCode": http?.statusCode ?? 0,
                "headers": headers,
                "body": bodyText,
                "raw": bodyText
            ]
            if let data = try? JSONSerialization.data(withJSONObject: payload),
               let json = String(data: data, encoding: .utf8) {
                self.deliverHTTP(callbackID, error: nil, body: json)
            } else {
                self.deliverHTTP(callbackID, error: "响应解析失败", body: nil)
            }
        }.resume()
    }

    private func deliverHTTP(_ callbackID: String, error: String?, body: String?) {
        DispatchQueue.main.async {
            let errorLiteral = error.map { self.jsLiteral($0) } ?? "null"
            let bodyLiteral = body.map { self.jsLiteral($0) } ?? "null"
            let js = "__deliver(" + self.jsLiteral(callbackID) + ", " + errorLiteral + ", " + bodyLiteral + ")"
            self.ctx?.evaluateScript(js)
        }
    }
}