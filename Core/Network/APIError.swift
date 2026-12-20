import Foundation

/// 网络层统一错误。
///
/// 与 Android 端 `ICallback` 的自造错误码(1000~1006)保持语义对齐,
/// 但用 enum 而不是魔法数字,避免 Android 端那种 `1000` 满天飞的可维护性问题。
enum APIError: LocalizedError {

    /// URL 拼装失败(配置错误)
    case invalidURL

    /// 需要登录但本地无 token
    case notAuthenticated

    /// 后端返回 `ResultEnum.TOKEN_OVERDUE`(code = 2)
    case tokenExpired

    /// 业务失败:后端返回 `code != 1` 且不是 token 过期
    case business(code: Int, message: String)

    /// HTTP 层失败
    case http(status: Int, body: String?)

    /// JSON 结构不符合预期
    case decoding(message: String)

    /// 传输层失败(断网 / 超时 / DNS)
    case transport(message: String)

    /// 主动取消
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "服务地址配置有误"
        case .notAuthenticated:
            return "请先登录"
        case .tokenExpired:
            return "登录已过期,请重新登录"
        case let .business(_, message):
            return message
        case let .http(status, body):
            if let body, !body.isEmpty { return "网络异常(\(status)): \(body.prefix(120))" }
            return "网络异常(\(status))"
        case let .decoding(message):
            return "数据解析失败: \(message)"
        case let .transport(message):
            return message
        case .cancelled:
            return nil
        }
    }

    /// 是否值得重试(只对幂等请求有意义)
    var isRetryable: Bool {
        switch self {
        case let .transport(message):
            return !message.contains("已取消")
        case .http(let status, _):
            return status >= 500
        default:
            return false
        }
    }

    /// 是否属于「需要跳登录」的语义
    var requiresReauthentication: Bool {
        switch self {
        case .tokenExpired, .notAuthenticated:
            return true
        case let .business(code, _):
            // 后端若干「未登录」语义都用 0 返回,靠文案兜底
            return code == 0 && false
        default:
            return false
        }
    }

    static func from(_ error: Error) -> APIError {
        if let apiError = error as? APIError { return apiError }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cancelled:
                return .cancelled
            case .timedOut:
                return .transport(message: "请求超时,请检查网络")
            case .notConnectedToInternet, .networkConnectionLost:
                return .transport(message: "网络不可用")
            case .cannotFindHost, .cannotConnectToHost:
                return .transport(message: "无法连接服务器")
            default:
                return .transport(message: "网络异常(\(urlError.code.rawValue))")
            }
        }
        return .transport(message: error.localizedDescription)
    }
}
