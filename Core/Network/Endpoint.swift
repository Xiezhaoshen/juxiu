import Foundation

enum HTTPMethod: String {
    case get = "GET"
    case post = "POST"
}

/// 一次 API 调用的描述。
///
/// 后端 App 端**全部是表单 POST**(`@FormUrlEncoded`),极少 GET。
/// 这里保留 GET 只是为了兼容个别查询接口。
struct Endpoint {

    let path: String
    let method: HTTPMethod
    let parameters: [String: String]
    let requiresAuth: Bool
    /// 少数接口(`@RequestBody`)要求 JSON 字符串体,例如海底探险批量下注。
    /// 非 nil 时 APIClient 用 `application/json` 发送它,而不是表单。
    let jsonBody: [String: Any]?

    init(path: String,
         method: HTTPMethod = .post,
         parameters: [String: String] = [:],
         requiresAuth: Bool = true,
         jsonBody: [String: Any]? = nil) {
        self.path = path
        self.method = method
        self.parameters = parameters
        self.requiresAuth = requiresAuth
        self.jsonBody = jsonBody
    }

    /// 便于链式追加参数
    func adding(_ extra: [String: String]) -> Endpoint {
        var merged = parameters
        merged.merge(extra) { _, new in new }
        return Endpoint(path: path, method: method, parameters: merged,
                        requiresAuth: requiresAuth, jsonBody: jsonBody)
    }

    /// 把常见类型的参数转成字符串字典,避免调用处到处写 `String(...)`
    static func params(_ pairs: (String, Any?)...) -> [String: String] {
        var result: [String: String] = [:]
        for (key, value) in pairs {
            guard let value else { continue }
            switch value {
            case let string as String:
                result[key] = string
            case let int as Int:
                result[key] = String(int)
            case let int64 as Int64:
                result[key] = String(int64)
            case let double as Double:
                result[key] = String(double)
            case let bool as Bool:
                result[key] = bool ? "1" : "0"
            default:
                result[key] = "\(value)"
            }
        }
        return result
    }
}
