import Foundation

extension API {
    enum Exchange {
        /// 星钻兑换金币(安卓 `URL_USERACCOUNT_EXCHANGE_TWO`,GET,参数 diamondNum)。
        static let diamondToGold = "bill/integralBill/goldExchangeTwo"
        /// 钻石兑换金币(安卓 `URL_USERACCOUNT_EXCHANGE`,GET,参数 diamondNum)。
        static let diamondToGoldOne = "bill/integralBill/goldExchange"
    }
}

enum ExchangeService {

    /// 星钻余额。来自 `user/userExtend/getUserMoney`。
    static func loadDiamondBalance() async throws -> Double {
        let raw = try await APIClient.shared.request(
            Endpoint(path: API.Account.myMoney, method: .get),
            as: JSONObject.self
        )
        let nested = raw.object("userExtend", "user") ?? raw
        return nested.double("diamondNum", "diamond_num") ?? 0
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

    static func exchange(diamonds: Double) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Exchange.diamondToGold,
                     method: .get,
                     parameters: Endpoint.params(("diamondNum", ExchangeFormatter.number(diamonds))))
        )
    }

    /// 钻石(非星钻)兑换金币。安卓 `URL_USERACCOUNT_EXCHANGE`。
    static func exchangeDiamond(diamonds: Double) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Exchange.diamondToGoldOne,
                     method: .get,
                     parameters: Endpoint.params(("diamondNum", ExchangeFormatter.number(diamonds))))
        )
    }
}
