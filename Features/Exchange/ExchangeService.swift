import Foundation

extension API {
    enum Exchange {
        /// 星钻兑换金币(安卓 `URL_USERACCOUNT_EXCHANGE_TWO`,GET,参数 diamondNum)。
        static let diamondToGold = "bill/integralBill/goldExchangeTwo"
        /// 钻石兑换金币(安卓 `URL_USERACCOUNT_EXCHANGE`,GET,参数 diamondNum)。
        static let diamondToGoldOne = "bill/integralBill/goldExchange"
    }
}

/// 兑换币种。
///
/// - `diamond`: 钻石(`diamondNum`) → 金币,接口 `goldExchange`
/// - `starDiamond`: 星钻(`beDiamondNum`) → 金币,接口 `goldExchangeTwo`
enum ExchangeKind: Int, CaseIterable {
    case diamond = 0
    case starDiamond = 1

    var title: String {
        self == .diamond ? "钻石兑换" : "星钻兑换"
    }

    var unitName: String {
        self == .diamond ? "钻石" : "星钻"
    }

    var balanceKey: String {
        self == .diamond ? "diamondNum" : "beDiamondNum"
    }

    var path: String {
        self == .diamond ? API.Exchange.diamondToGoldOne : API.Exchange.diamondToGold
    }
}

enum ExchangeService {

    /// 兑换币种余额。优先 `user/userExtend/getUserMoney`,失败时回退
    /// `user/userExtend/detail`。
    static func loadBalance(kind: ExchangeKind) async throws -> Double {
        do {
            let raw = try await APIClient.shared.request(
                Endpoint(path: API.Account.myMoney, method: .get),
                as: JSONObject.self
            )
            let nested = raw.object("userExtend", "user") ?? raw
            return nested.double(kind.balanceKey) ?? 0
        } catch {
            Log.warn("getUserMoney 失败,回退 userExtend/detail:\(error.localizedDescription)")
        }
        let detail = try await UserExtendService.fetchDetail()
        let nested = detail.object("userExtend", "user") ?? detail
        return nested.double(kind.balanceKey) ?? 0
    }

    /// 兑换档位:复用充值菜单 `type=2`(安卓同款)。
    static func loadOptions() async throws -> [ExchangeOption] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Recharge.menu,
                     method: .get,
                     parameters: Endpoint.params(("type", 2)),
                     requiresAuth: false),
            as: JSONArrayPayload.self
        )
        return payload.items.map(ExchangeOption.init)
    }

    /// 兑换比例配置(`moneyConvert/diamondToGold`),用于输入框提示。
    static func loadRate() async -> Double? {
        do {
            let raw = try await APIClient.shared.request(
                Endpoint(path: API.Config.query,
                         method: .get,
                         parameters: Endpoint.params(
                            ("configGroup", "moneyConvert"),
                            ("configName", "diamondToGold")
                         )),
                as: JSONObject.self
            )
            return raw.string("configValue").flatMap { Double($0) }
        } catch {
            Log.warn("读取兑换比例失败:\((error as? LocalizedError)?.errorDescription ?? "")")
            return nil
        }
    }

    /// 兑换(`goldExchange` / `goldExchangeTwo` 由 `kind` 决定)。
    static func exchange(kind: ExchangeKind, diamonds: Double) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: kind.path,
                     method: .get,
                     parameters: Endpoint.params(("diamondNum", ExchangeFormatter.number(diamonds))))
        )
    }
}
