import Foundation

/// 爵位(线上即“VIP 中心”对应的页面)。
///
/// 线上 `level/levelPeerage/myPeerageBuy` 返回 `LevelPeerageVo` 列表:
/// `id`、`name`、`image`、`price`、`sort`、`isBuy`、`expireTime`、
/// `equitieList`。旧接口字段 `integral_num` / `month_num` / `equity_type`
/// 仍作为兼容兜底保留。
///
/// 「购买爵位」在充值 `type = 3`,后端 `RechargeServiceImpl.applePay`
/// 支持 `peerageId` + `monthNum`;但线上接口目前没有下发 IAP 商品 ID,
/// 所以 iOS 只能展示,购买按钮会明确提示“尚未配置”。
struct Peerage {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "peerageId") ?? "" }
    var name: String { raw.string("name", "peerageName", "title") ?? "爵位" }
    var icon: String? { raw.string("icon", "image", "iconUrl") }

    /// 当前用户是否已购买该爵位(线上字段 `isBuy`,0/1)。
    var isBought: Bool { (raw.int("isBuy", "is_buy") ?? 0) == 1 }

    /// 到期时间(线上字段 `expireTime`,yyyy-MM-dd)。
    var expireTime: String? { raw.string("expireTime", "expire_time") }

    /// 等级序号(VIP1~VIP6)
    var level: Int { raw.int("level", "sort", "grade") ?? 0 }

    /// 价格(虚拟币)。后端字段为 `integralNum`。
    var price: Double { raw.double("integralNum", "price", "money") ?? 0 }

    /// 可购买的月数选项。后端 `month_num` 可能是 `"1,3,12"` 或数组。
    var monthOptions: [Int] {
        if let list = raw.value("monthNum", "month_num", "months") as? [Int], !list.isEmpty {
            return list.sorted()
        }
        if let text = raw.string("monthNum", "month_num", "months") {
            let parsed = text
                .split(whereSeparator: { $0 == "," || $0 == "，" || $0 == "|" })
                .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
                .filter { $0 > 0 }
            if !parsed.isEmpty { return parsed.sorted() }
        }
        // 兜底:按月售卖
        return [1]
    }

    /// 权益列表。
    ///
    /// 线上 `myPeerageBuy` 返回的是 `equitieList` 对象数组(每项有 `title`),
    /// 旧接口字段 `equity_type` 则是逗号分隔的名称,两种都兼容。
    var rights: [String] {
        if let list = raw.array("equitieList", "equities") {
            let titles = list.compactMap { item -> String? in
                guard let title = item.string("title", "equityName", "name") else { return nil }
                return Self.clean(title)
            }
            if !titles.isEmpty { return titles }
        }
        if let list = raw.value("equityType", "equity_type", "rights") as? [String] {
            return list.compactMap(Self.clean)
        }
        if let text = raw.string("equityType", "equity_type", "rights", "equityName") {
            return text
                .split(whereSeparator: { $0 == "," || $0 == "，" || $0 == "|" || $0 == "、" })
                .compactMap { Self.clean(String($0)) }
        }
        return []
    }

    private static func clean(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 购买所需 IAP 商品 ID。
    ///
    /// **后端目前没有这一列**(`zb_user_recharge_menu` 只有 `productId`,
    /// 那是充值档位的商品 ID,不是爵位的)。
    /// 在 App Store Connect 建好爵位商品、后端补上映射之前,
    /// 爵位在 iOS 上只能展示、不能购买 —— 这一点必须在 UI 上明说,
    /// 而不是给一个点了没反应的按钮。
    var iapProductId: String? {
        let value = raw.string("productId", "iosProductId")
        return (value?.isEmpty ?? true) ? nil : value
    }

    var canPurchase: Bool { iapProductId != nil }

    // MARK: - 展示

    var priceText: String {
        "\(WalletBill.format(price)) 金币"
    }

    /// 按最低月数折算的单月价,用于对比
    var monthlyPriceText: String? {
        guard let first = monthOptions.first, first > 0, price > 0 else { return nil }
        let monthly = price / Double(first)
        return "\(WalletBill.format(monthly)) / 月"
    }
}

/// 爵位服务。
enum PeerageService {

    /// 爵位列表与当前已购买的爵位。
    ///
    /// 线上 `level/levelPeerage/myPeerageBuy` 的 `data` 是
    /// `RestResult<List<LevelPeerageVo>>` 里的扁平数组,已购状态在每项的
    /// `isBuy` 字段上,不再有单独的 `peerage` 字典。
    static func fetch() async throws -> (mine: Peerage?, list: [Peerage]) {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(path: API.Level.myPeerage, method: .get),
            as: [JSONObject].self
        ) ?? []
        let peerages = items.map(Peerage.init)
        return (peerages.first(where: { $0.isBought }), peerages)
    }
}
