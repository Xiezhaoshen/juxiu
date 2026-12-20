import Foundation

/// 客户端能力开关。
///
/// 对应后端新增的 `zb_client_config` 表(见 `backend-patch/sql/V2_ios_adaptation.sql`)。
///
/// **它替代的是 `isIosRacking`,但两者有本质区别,不要混淆:**
///
/// | | `isIosRacking`(现状) | `ClientConfig`(本方案) |
/// |---|---|---|
/// | 机制 | 按用户 ID 白名单 + 版本号,运行时隐藏充值入口 | 按平台/版本/地区下发能力值 |
/// | 谁看得见 | 审核员看见阉割版,真实用户看见完整版 | 所有人看见同一个版本 |
/// | App Store | 违反 2.3.1(隐藏功能)、3.1.1(规避内购) | 合规,属于平台间产品差异 |
///
/// 合法用法示例:iOS 永久不提供概率玩法(5.3 赌博)、iOS 不给第三方支付入口(3.1.1)。
/// **不合法用法示例**:「审核期把充值藏起来,过审后放开」—— 这仍然会被判违规,
/// 无论技术实现多干净。是否处于审核期,不该由代码判断。
struct ClientConfig: Equatable {

    /// 能力项。新增时同步更新 `defaults`。
    enum Feature: String, CaseIterable {
        /// 概率玩法(海底探险 / 杀鬼子 / 捕鱼 / 转盘 / 盲盒)
        case gameEnabled = "game_enabled"
        /// 转盘抽奖
        case lotteryEnabled = "lottery_enabled"
        /// 第三方支付(支付宝 / 微信)
        case thirdPartyPay = "third_party_pay"
        /// 苹果内购
        case iapEnabled = "iap_enabled"
    }

    private let values: [String: String]

    /// iOS 的默认值。
    ///
    /// **默认值就是「最严格」的那一档**,而不是「最松」的。
    /// 理由:如果服务端配置没拉到(断网、接口异常、后端还没部署),
    /// 宁可少一个玩法,也不能意外露出违规能力 —— 后者代价是下架。
    static let defaults: [String: String] = [
        Feature.gameEnabled.rawValue: "0",
        Feature.lotteryEnabled.rawValue: "0",
        Feature.thirdPartyPay.rawValue: "0",
        Feature.iapEnabled.rawValue: "1"
    ]

    init(values: [String: String] = [:]) {
        var merged = Self.defaults
        merged.merge(values) { _, new in new }
        self.values = merged
    }

    func isEnabled(_ feature: Feature) -> Bool {
        Self.parseBool(values[feature.rawValue])
    }

    /// 原始字符串值,便于日志排查。
    func rawValue(for feature: Feature) -> String? {
        values[feature.rawValue]
    }

    private static func parseBool(_ raw: String?) -> Bool {
        guard let raw else { return false }
        switch raw.lowercased() {
        case "1", "true", "yes", "on":
            return true
        default:
            return false
        }
    }
}

/// 能力开关的拉取与缓存。
///
/// 两个设计决定:
/// 1. **拉取失败不阻塞启动**。用 `defaults` 兜底,后台重试。
/// 2. **带本地缓存**。冷启动不再等一次网络往返,进页面立刻能判断能力。
final class ClientConfigService {

    static let shared = ClientConfigService()

    private let cacheKey = "juxiu.clientConfig"
    private let cacheTimeKey = "juxiu.clientConfig.time"
    private let cacheTTL: TimeInterval = 300

    private(set) var config: ClientConfig

    private init() {
        config = ClientConfig(values: Self.loadCache())
    }

    // MARK: - 刷新

    /// 拉取服务端配置。失败时保留旧值(或默认值),不抛出。
    func refresh() async {
        do {
            let raw = try await APIClient.shared.request(
                Endpoint(
                    path: API.Config.clientConfig,
                    parameters: Endpoint.params(
                        ("platform", "ios"),
                        ("bundleId", Bundle.main.bundleIdentifier),
                        ("version", AppConfig.version),
                        ("build", AppConfig.build)
                    ),
                    requiresAuth: false
                ),
                as: JSONObject.self
            )

            let values = Self.parse(raw)
            config = ClientConfig(values: values)
            Self.saveCache(values)
            Log.net("能力开关已刷新:\(values)")
        } catch {
            Log.warn("能力开关拉取失败,沿用本地值:\((error as? LocalizedError)?.errorDescription ?? "")")
        }
    }

    /// 缓存过期则刷新。进前台或进房间前调用。
    func refreshIfNeeded() async {
        if let last = UserDefaults.standard.object(forKey: cacheTimeKey) as? Date,
           Date().timeIntervalSince(last) < cacheTTL {
            return
        }
        await refresh()
    }

    // MARK: - 便捷

    func isEnabled(_ feature: ClientConfig.Feature) -> Bool {
        config.isEnabled(feature)
    }

    // MARK: - 解析

    /// 服务端可能返回两种形态:
    /// - `{ "game_enabled": "0", "iap_enabled": "1" }`
    /// - `{ "features": [ { "featureKey": "game_enabled", "featureValue": "0" } ] }`
    private static func parse(_ raw: JSONObject) -> [String: String] {
        var result: [String: String] = [:]

        // 形态 A:直接是键值对
        for feature in ClientConfig.Feature.allCases {
            if let value = raw.string(feature.rawValue) {
                result[feature.rawValue] = value
            }
        }

        // 形态 B:数组包一层
        if let list = raw.array("features", "list", "rows") {
            for item in list {
                guard let key = item.string("featureKey", "key", "name"),
                      let value = item.string("featureValue", "value") else { continue }
                result[key] = value
            }
        }

        return result
    }

    // MARK: - 缓存

    private static func loadCache() -> [String: String] {
        UserDefaults.standard.dictionary(forKey: "juxiu.clientConfig") as? [String: String] ?? [:]
    }

    private static func saveCache(_ values: [String: String]) {
        UserDefaults.standard.set(values, forKey: "juxiu.clientConfig")
        UserDefaults.standard.set(Date(), forKey: "juxiu.clientConfig.time")
    }
}
