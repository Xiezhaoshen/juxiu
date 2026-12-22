import Foundation

/// HTTP 客户端。整个 App 只有这一个出口。
///
/// 与 Android 端 `NoHttpRequestImpl` 的关键差异:
/// 1. Android 每次请求都 `new Retrofit.Builder()`(无连接池复用),这里复用单例 `URLSession`
/// 2. Android 的响应日志会把 `TOKEN` 打进 logcat,这里默认脱敏
/// 3. Android 用字符串替换兜底脏数据,这里在 `JSONNormalizer` 里集中处理
final class APIClient {

    static let shared = APIClient()

    /// token 过期时回调(切主线程)。由 `SceneDelegate` 挂载,用于弹登录。
    var onSessionExpired: (() -> Void)?

    private let session: URLSession
    private let decoder = JSONDecoder()
    private let baseURL: URL

    private init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = AppConfig.requestTimeout
        configuration.timeoutIntervalForResource = AppConfig.requestTimeout * 2
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpAdditionalHeaders = [
            "Accept": "application/json"
        ]
        session = URLSession(configuration: configuration)
        baseURL = AppConfig.apiBaseURL
    }

    // MARK: - 对外接口

    /// 请求并解码 `data` 字段为给定类型。
    func request<T: Decodable>(_ endpoint: Endpoint, as type: T.Type) async throws -> T {
        let payload = try await perform(endpoint)
        guard let payload, !(payload is NSNull) else {
            throw APIError.decoding(message: "接口 \(endpoint.path) 未返回 data")
        }
        return try decode(payload, as: T.self, path: endpoint.path)
    }

    /// 请求并解码 `data` 字段,允许为空。
    func requestOptional<T: Decodable>(_ endpoint: Endpoint, as type: T.Type) async throws -> T? {
        let payload = try await perform(endpoint)
        guard let payload, !(payload is NSNull) else { return nil }
        return try decode(payload, as: T.self, path: endpoint.path)
    }

    /// 只关心成功与否,不关心 `data`。
    func requestVoid(_ endpoint: Endpoint) async throws {
        _ = try await perform(endpoint)
    }

    // MARK: - 自检用

    struct Inspection {
        let endpoint: String
        let code: Int
        let message: String
        let httpStatus: Int
        let elapsed: TimeInterval
        let prettyJSON: String
    }

    /// 不做类型解码,原样吐出响应,供「接口自检」页排错。
    ///
    /// 之所以需要这个:后端字段命名 camelCase / snake_case 混用,
    /// 在拿到真实报文前盲写模型风险很高。先看报文,再定模型。
    func inspect(_ endpoint: Endpoint) async throws -> Inspection {
        let start = Date()
        let (data, response) = try await rawPerform(endpoint)
        let elapsed = Date().timeIntervalSince(start)
        let httpStatus = (response as? HTTPURLResponse)?.statusCode ?? -1

        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let code = Self.intValue(object?["code"])
        let message = object?["msg"] as? String ?? ""
        let pretty = Self.prettyPrinted(data) ?? String(data: data, encoding: .utf8) ?? "<binary>"

        return Inspection(endpoint: endpoint.path,
                          code: code,
                          message: message,
                          httpStatus: httpStatus,
                          elapsed: elapsed,
                          prettyJSON: pretty)
    }

    // MARK: - 核心

    /// 执行请求并返回 `data` 字段(可能为 nil / NSNull)。
    private func perform(_ endpoint: Endpoint) async throws -> Any? {
        let (data, response) = try await rawPerform(endpoint)
        let httpStatus = (response as? HTTPURLResponse)?.statusCode ?? -1

        guard (200...299).contains(httpStatus) else {
            throw APIError.http(status: httpStatus, body: String(data: data, encoding: .utf8))
        }

        guard var object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            let preview = String(data: data, encoding: .utf8)?.prefix(200) ?? "<binary>"
            throw APIError.decoding(message: "响应不是 JSON 对象: \(preview)")
        }

        object = JSONNormalizer.sanitizeDataField(object)

        let code = Self.intValue(object["code"])
        let message = (object["msg"] as? String) ?? (object["message"] as? String) ?? ""

        if code == AppConfig.tokenExpiredCode {
            Log.net("\(endpoint.path) → token 过期")
            throw APIError.tokenExpired
        }

        guard code == AppConfig.successCode else {
            throw APIError.business(code: code, message: message.isEmpty ? "操作失败" : message)
        }

        return object["data"]
    }

    private func rawPerform(_ endpoint: Endpoint) async throws -> (Data, URLResponse) {
        let request = try makeRequest(endpoint)

        var attempt = 0
        while true {
            do {
                let (data, response) = try await session.data(for: request)

                if let http = response as? HTTPURLResponse {
                    if http.statusCode == 401 || http.statusCode == 403 {
                        throw APIError.tokenExpired
                    }
                }

                Log.net("\(endpoint.method.rawValue) \(endpoint.path) ← \(Self.loggableBodyLength(data)) bytes")
                return (data, response)

            } catch {
                let apiError = APIError.from(error)
                let canRetry = endpoint.method == .get
                    && apiError.isRetryable
                    && attempt < AppConfig.maxRetryCount
                if canRetry {
                    attempt += 1
                    // localizedDescription 已是非可选 String,不需要 ?? ""
                    Log.warn("重试 \(endpoint.path) 第 \(attempt) 次: \(apiError.localizedDescription)")
                    try await Task.sleep(nanoseconds: UInt64(attempt) * 400_000_000)
                    continue
                }
                throw apiError
            }
        }
    }

    /// 把参数编码成查询串。
    /// `.urlQueryAllowed` 会放行 `&` `=` `+`,这些在值里必须再转义,
    /// 所以用更严格的字符集。
    private static func urlQuery(_ parameters: [String: String]) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+?#")
        return parameters
            .map { key, value in
                let k = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
                let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
                return "\(k)=\(v)"
            }
            .joined(separator: "&")
    }

    private func makeRequest(_ endpoint: Endpoint) throws -> URLRequest {
        let path = endpoint.path.hasPrefix("/") ? String(endpoint.path.dropFirst()) : endpoint.path
        guard let url = URL(string: path, relativeTo: baseURL) else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = endpoint.method.rawValue
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if endpoint.jsonBody == nil {
            request.setValue("application/x-www-form-urlencoded; charset=utf-8",
                             forHTTPHeaderField: "Content-Type")
        }
        request.setValue(AppConfig.clientTypeHeader, forHTTPHeaderField: "type")
        request.setValue(AppConfig.version, forHTTPHeaderField: "version")
        request.setValue(AppConfig.build, forHTTPHeaderField: "versionNum")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if endpoint.requiresAuth {
            guard let token = TokenStore.shared.token, !token.isEmpty else {
                throw APIError.notAuthenticated
            }
            request.setValue(token, forHTTPHeaderField: AppConfig.tokenHeaderName)
        } else if let token = TokenStore.shared.token, !token.isEmpty {
            // 免登录接口也带上,便于后端识别已登录用户(总览页等)
            request.setValue(token, forHTTPHeaderField: AppConfig.tokenHeaderName)
        }

        if endpoint.method == .post {
            if let jsonBody = endpoint.jsonBody {
                request.setValue("application/json; charset=utf-8",
                                 forHTTPHeaderField: "Content-Type")
                request.httpBody = try JSONSerialization.data(withJSONObject: jsonBody)
            } else {
                request.httpBody = Self.formEncoded(endpoint.parameters)
            }
        } else if !endpoint.parameters.isEmpty {
            // 不用 URLComponents:它是相对 URL(baseURL + path)时行为不稳,
            // 实测 `dynamic/dynamic/list` 这类 GET 会产出一个系统判定为
            // 「不支持的 URL」(-1002)的结果,请求根本发不出去。
            // 直接拼查询串,编码自己控制,行为确定。
            let separator = url.absoluteString.contains("?") ? "&" : "?"
            guard let finalURL = URL(string: url.absoluteString
                                     + separator
                                     + Self.urlQuery(endpoint.parameters)) else {
                throw APIError.invalidURL
            }
            request.url = finalURL
            Log.net("GET 最终地址 \(finalURL.absoluteString)")
        }

        return request
    }

    private func decode<T: Decodable>(_ payload: Any, as type: T.Type, path: String) throws -> T {
        guard JSONSerialization.isValidJSONObject(payload) else {
            throw APIError.decoding(message: "\(path) 的 data 不是合法 JSON 对象")
        }
        do {
            let data = try JSONSerialization.data(withJSONObject: payload)
            return try decoder.decode(T.self, from: data)
        } catch let error as DecodingError {
            throw APIError.decoding(message: "\(path) → \(Self.describe(error))")
        } catch {
            throw APIError.decoding(message: "\(path) → \(error.localizedDescription)")
        }
    }

    // MARK: - 工具

    private static func formEncoded(_ parameters: [String: String]) -> Data? {
        guard !parameters.isEmpty else { return nil }
        let body = parameters
            .sorted { $0.key < $1.key }
            .map { "\(percentEscape($0.key))=\(percentEscape($0.value))" }
            .joined(separator: "&")
        return body.data(using: .utf8)
    }

    private static func percentEscape(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }

    private static func intValue(_ any: Any?) -> Int {
        switch any {
        case let int as Int: return int
        case let number as NSNumber: return number.intValue
        case let string as String: return Int(string) ?? -1
        default: return -1
        }
    }

    private static func prettyPrinted(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              JSONSerialization.isValidJSONObject(object),
              let pretty = try? JSONSerialization.data(withJSONObject: object,
                                                       options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        else { return nil }
        return String(data: pretty, encoding: .utf8)
    }

    private static func loggableBodyLength(_ data: Data) -> Int {
        data.count
    }

    private static func describe(_ error: DecodingError) -> String {
        switch error {
        case let .keyNotFound(key, context):
            return "缺少字段 \(key.stringValue) @\(context.codingPath.map(\.stringValue).joined(separator: "."))"
        case let .typeMismatch(type, context):
            return "类型不匹配,期望 \(type) @\(context.codingPath.map(\.stringValue).joined(separator: "."))"
        case let .valueNotFound(type, context):
            return "值为空,期望 \(type) @\(context.codingPath.map(\.stringValue).joined(separator: "."))"
        case let .dataCorrupted(context):
            return "数据损坏 @\(context.codingPath.map(\.stringValue).joined(separator: "."))"
        @unknown default:
            return "未知解析错误"
        }
    }
}
