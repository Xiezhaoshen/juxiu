import Foundation

enum AppEnvironmentKind: String {
    case development
    case staging
    case production
}

/// 全局配置。
///
/// 设计原则:**任何密钥都不进源码**。
/// Android 端把 `SDKAPPID` / `SECRETKEY` / 签名口令硬编码在
/// `GenerateTestUserSig.java` 与 `app/build.gradle` 里,这是本次重写必须修掉的头号问题。
/// 这里所有敏感项统一从 `Info.plist`(由 `Configs/*.xcconfig` 注入)读取,
/// 源码仓库中只保留占位符。
enum AppConfig {

    // MARK: - 环境

    static let environment: AppEnvironmentKind = {
        let raw = Bundle.main.object(forInfoDictionaryKey: "AppEnvironment") as? String ?? "production"
        return AppEnvironmentKind(rawValue: raw) ?? .production
    }()

    // MARK: - 服务端

    /// 后端根地址。Android 端见 `config.gradle` 的 `host`。
    static var apiHost: String {
        string(for: "APIHost", fallback: "https://app.fspenghui.com/")
    }

    /// App 端 context-path,对应后端 `server.servlet.context-path=/hzyy-app`。
    static var apiPathPrefix: String {
        string(for: "APIPathPrefix", fallback: "hzyy-app/api/v1/")
    }

    static var apiBaseURL: URL {
        let host = apiHost.hasSuffix("/") ? apiHost : apiHost + "/"
        let prefix = apiPathPrefix.hasPrefix("/") ? String(apiPathPrefix.dropFirst()) : apiPathPrefix
        let prefixSlashed = prefix.hasSuffix("/") ? prefix : prefix + "/"
        // 兜底:配置写错时不要 crash,退回线上地址
        return URL(string: host + prefixSlashed)
            ?? URL(string: "https://app.fspenghui.com/hzyy-app/api/v1/")!
    }

    // MARK: - 客户端标识

    /// 后端 `Client` 枚举:1 = Android,2 = iOS,3 = 小程序。见 `Client.java`。
    static let clientId: Int = 2

    /// 请求头 `type` 的取值。后端按此区分设备。
    static let clientTypeHeader = "iOS"

    /// 请求头里 token 的字段名。后端 `DefContants.X_ACCESS_TOKEN = "TOKEN"`。
    static let tokenHeaderName = "TOKEN"

    // MARK: - 版本

    static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    }

    static var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
    }

    static var displayName: String {
        Bundle.main.infoDictionary?["CFBundleDisplayName"] as? String ?? "炬秀直播"
    }

    static var isDebugLoggingEnabled: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    // MARK: - 腾讯云(TRTC / IM)

    /// 腾讯云 TRTC/IM 的 SDKAppID。为空时相关能力自动降级为「未配置」。
    static var tencentSDKAppID: Int32 {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "TencentSDKAppID") as? String,
              let value = Int32(raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              value > 0 else { return 0 }
        return value
    }

    /// UserSig 由**服务端签发**。
    /// 后端已提供 `user/obtainUsersig`,Android 端却仍在客户端本地用硬编码 SECRETKEY 计算 userSig,
    /// 属于严重安全缺陷。iOS 端从这里拿票据,绝不在客户端持有 SECRETKEY。
    static let userSigEndpointPath = "user/obtainUsersig"

    // MARK: - 规则

    /// 后端 `ResultEnum.OPERATION_SUCCESS = 1`。
    static let successCode = 1

    /// 后端 `ResultEnum.TOKEN_OVERDUE = 2`。
    static let tokenExpiredCode = 2

    /// 一次请求的重试次数(仅对幂等 GET 生效)。
    static let maxRetryCount = 2

    static let requestTimeout: TimeInterval = 20

    // MARK: - Helper

    private static func string(for key: String, fallback: String) -> String {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              !value.isEmpty,
              !value.hasPrefix("$(") else {
            return fallback
        }
        return value
    }
}
