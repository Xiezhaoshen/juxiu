import Foundation

extension API {

    /// 平台教学配置接口。
    ///
    /// 安卓 `MineFragment` →「更多服务-平台教学」→
    /// `AgreementUtils.getConfig(activity, "平台教学", 51)`,最终请求
    /// `config/queryConfig?configGroup=protocol&configName=teachPlatform`。
    enum Teaching {
        static let config = "config/queryConfig"
    }
}

/// 平台教学配置。
///
/// 后端 `ConfigVO` 的字段是 `configValue`(链接)与 `title`;安卓直接把
/// `configValue` 丢给 `WebViewActivity`。
struct PlatformTeachingConfig {

    let url: URL
    let title: String

    init?(_ raw: JSONObject) {
        guard let value = raw.string("configValue", "value"),
              let resolved = Self.resolve(value) else {
            return nil
        }
        url = resolved
        title = raw.string("title") ?? "平台教学"
    }

    /// 只接受 http / https 的绝对地址。没有 scheme 的配置不会猜,
    /// 宁可提示配置错误,也不要把相对路径拼成一个打不开的网址。
    static func resolve(_ value: String) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty else {
            return nil
        }
        return components.url
    }
}

/// 平台教学服务。
enum TeachingService {

    /// 读取 `protocol/teachPlatform` 配置。
    static func fetchPlatformTeaching() async throws -> PlatformTeachingConfig {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.Teaching.config,
                method: .get,
                parameters: Endpoint.params(
                    ("configGroup", "protocol"),
                    ("configName", "teachPlatform")
                ),
                requiresAuth: false
            ),
            as: JSONObject.self
        )
        guard let raw, !raw.isEmpty else {
            throw APIError.business(code: -1, message: "平台教学暂未配置")
        }
        guard let config = PlatformTeachingConfig(raw) else {
            throw APIError.business(code: -1, message: "平台教学地址配置无效")
        }
        return config
    }
}
