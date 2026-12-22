import Foundation

/// 钱包补充接口。
///
/// 这里只放后端**确实存在**的接口;不存在的安卓路径
/// (`userAccount/rechargeBill`、`individual/revenueInformation`、
/// `userAccount/getMyInviteUser`、`sby/*`)不声明,避免运行时 404。
enum WalletExtrasService {

    /// 钻石流水(后端 `bill/integralBill/diamondList`,GET)。
    /// - Parameters:
    ///   - filter: 全部 / 收入 / 支出
    ///   - month: `yyyy-MM`
    ///   - page: 从 1 开始
    static func fetchDiamondBills(filter: DiamondBillFilter,
                                  month: String,
                                  page: Int,
                                  pageSize: Int = 10) async throws -> (items: [DiamondBillRecord], total: Int) {
        // 这里不用 `Endpoint.params`,因为 `inOut` 是可选值:
        // 可选值直接塞进 `Any?` 会在部分 Swift 版本里被包成 `Optional(...)`,
        // 后端拿不到干净的数字。显式构造字典,全部不传。
        var parameters: [String: String] = [
            "monthDay": month,
            "pageNum": String(page),
            "pageSize": String(pageSize)
        ]
        if let inOut = filter.inOut {
            parameters["inOut"] = String(inOut)
        }

        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.WalletExtras.diamondBill,
                method: .get,
                parameters: parameters
            ),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(DiamondBillRecord.init), result.count)
    }

    /// 钻石余额。复用 `user/userExtend/getUserMoney`,与钱包页/兑换页一致。
    static func fetchDiamondBalance() async throws -> Double {
        let raw = try await APIClient.shared.request(
            Endpoint(path: API.Account.myMoney, method: .get),
            as: JSONObject.self
        )
        let nested = raw.object("userExtend", "user") ?? raw
        return nested.double("diamondNum", "diamond_num") ?? 0
    }
}
