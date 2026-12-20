import Foundation

/// 爵位。
///
/// 对应后端表 `zb_level_peerage`:`level`、`name`、`icon`、`integral_num`(价格)、
/// `month_num`(可购月数)、`equity_type`(权益)。
///
/// 后端注释里已写明「购买爵位」在充值 `type = 3`,并且 `RechargeServiceImpl.applePay`
/// 支持 `peerageId` + `monthNum` 两个参数 —— 说明**爵位本来就是按 IAP 设计的**,
/// 只是当年 iOS 端没做出来。
struct Peerage {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "peerageId") ?? "" }
    var name: String { raw.string("name", "peerageName", "title") ?? "爵位" }
    var icon: String? { raw.string("icon", "image", "iconUrl") }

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

    /// 权益列表。后端 `equity_type` 可能是逗号分隔的名称,也可能是数组。
    var rights: [String] {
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

    /// 我的爵位与可购买列表。
    ///
    /// `level/levelPeerage/myPeerageBuy` 一个接口同时返回「我的爵位」和「可购买列表」,
    /// 字段结构不统一,所以这里拆成两个解析:
    /// - 我的:可能在 `peerage` / `myPeerage` 里
    /// - 列表:可能在 `list` / `rows` / `peerageList` 里
    static func fetch() async throws -> (mine: Peerage?, list: [Peerage]) {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(path: API.Level.myPeerage, method: .get),
            as: JSONObject.self
        )

        guard let raw, !raw.isEmpty else { return (nil, []) }

        let mineObject = raw.object("peerage", "myPeerage", "userPeerage")
        let mine = mineObject.flatMap { obj -> Peerage? in
            obj.isEmpty ? nil : Peerage(obj)
        }

        var listObjects = raw.array("list", "rows", "peerageList") ?? []
        if listObjects.isEmpty, let nested = raw.object("data") {
            listObjects = nested.array("list", "rows", "peerageList") ?? []
        }

        return (mine, listObjects.map(Peerage.init))
    }
}
