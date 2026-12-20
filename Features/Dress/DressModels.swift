import Foundation

/// 装扮物品。
///
/// 对应表 `zb_goods`,`type` 决定它是什么:
/// 1 礼物 / 2 座驾 / 3 装扮 / 4 靓号 / 5 铭牌 / 6 主页背景。
///
/// 后端 `is_cycle`、`dress_type`、`expire_time` 三个字段决定「能不能穿、穿多久」,
/// 这里的重点是**过期判断** —— 算错的后果是用户穿着过期装扮却以为还有效,
/// 或者明明没过期却提示已失效。
struct DressItem {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "goodsId") ?? "" }
    /// 背包记录 ID。穿戴接口 `wearGoods(knapsackId, ...)` 用的是它。
    var knapsackId: String { raw.string("knapsackId", "id", "goodsId") ?? "" }
    var name: String { raw.string("name", "goodsName") ?? "装扮" }
    var image: String? { raw.string("image", "imageUrl", "icon") }
    /// 动态特效(SVGA / VAP)
    var animation: String? { raw.string("imageEffects", "effects", "animationUrl") }

    var type: Kind { Kind(rawValue: raw.int("type") ?? 3) ?? .dress }

    /// 是否正在佩戴
    var isWearing: Bool { raw.bool("isWear", "wearing", "isUse") ?? false }
    /// 是否已拥有(商城列表里为 false)
    var isOwned: Bool { raw.bool("isOwn", "owned", "isHave") ?? true }

    /// 到期时间。为空表示永久。
    var expireDate: Date? {
        guard let text = raw.string("expireTime", "expire_time", "endTime") else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // 后端有些脏数据用 `0000-00-00` 表示「永久」
        guard !trimmed.isEmpty, !trimmed.hasPrefix("0000") else { return nil }
        return DynamicPost.parse(trimmed)
    }

    /// 价格(商城用)
    var price: Double { raw.double("price") ?? 0 }

    // MARK: - 类型

    enum Kind: Int, CaseIterable {
        case gift = 1
        case mount = 2      // 座驾
        case dress = 3      // 装扮(头像框等)
        case prettyNumber = 4
        case nameplate = 5  // 铭牌
        case homepage = 6   // 主页背景

        var title: String {
            switch self {
            case .gift: return "礼物"
            case .mount: return "座驾"
            case .dress: return "装扮"
            case .prettyNumber: return "靓号"
            case .nameplate: return "铭牌"
            case .homepage: return "主页"
            }
        }

        /// 是否可穿戴(礼物和靓号不是「穿」的)
        var isWearable: Bool {
            switch self {
            case .gift, .prettyNumber: return false
            case .mount, .dress, .nameplate, .homepage: return true
            }
        }
    }

    // MARK: - 过期

    /// 是否已过期。无到期时间(永久)返回 false。
    func isExpired(now: Date = Date()) -> Bool {
        guard let expireDate else { return false }
        return expireDate <= now
    }

    /// 剩余天数。永久返回 nil,已过期返回 0。
    func remainingDays(now: Date = Date()) -> Int? {
        guard let expireDate else { return nil }
        let interval = expireDate.timeIntervalSince(now)
        guard interval > 0 else { return 0 }

        // 向上取整:还剩 0.5 天也算「1 天」
        return Int(ceil(interval / 86_400))
    }

    /// 有效期文案。
    ///
    /// 三种状态:永久 / 剩余 N 天 / 已过期。
    /// 「今天到期」单独处理,因为 `剩余 0 天` 读起来像已经过期了。
    func expireText(now: Date = Date()) -> String {
        guard let days = remainingDays(now: now) else { return "永久" }
        if days <= 0 { return "已过期" }
        if days == 1 { return "今天到期" }
        if days < 30 { return "剩余 \(days) 天" }

        let months = days / 30
        return "剩余约 \(months) 个月"
    }

    /// 是否可以穿戴。
    ///
    /// 三个条件缺一不可:已拥有、可穿戴类型、未过期。
    /// 少判任何一条,用户都会点出一个失败请求。
    func canWear(now: Date = Date()) -> Bool {
        isOwned && type.isWearable && !isExpired(now: now)
    }
}

/// 装扮服务。
enum DressService {

    static func fetchMine(type: DressItem.Kind? = nil) async throws -> [DressItem] {
        var params: [String: String] = ["pageNum": "1", "pageSize": "100"]
        if let type {
            params["type"] = "\(type.rawValue)"
        }

        let page = try await APIClient.shared.request(
            Endpoint(path: API.Goods.myDressCenter, method: .get, parameters: params),
            as: PageResult<JSONObject>.self
        )
        return page.items.map(DressItem.init)
    }

    static func wear(itemId: String) async throws {
        // 后端签名 `wearGoods(knapsackId, nameplateName)` —— 用背包记录 ID
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Goods.wear, method: .get, parameters: Endpoint.params(("knapsackId", itemId)))
        )
    }

    static func unwear(type: DressItem.Kind) async throws {
        // 后端签名 `unWearGoods(type)` —— 只按品类脱下,不指定具体物品
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Goods.unwear, method: .get, parameters: Endpoint.params(("type", type.rawValue)))
        )
    }
}
