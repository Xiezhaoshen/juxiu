import Foundation

extension API {
    enum Invite {
        /// 我的推广详情(后端要求已加入公会)。
        static let detail = "user/userInvite/myInviteDetail"
        /// 推广人数列表:`type`(1 今日 / 2 累计)。
        static let users = "user/userInvite/inviteUserList"
        /// 推广收入列表:`type`(1 今日 / 2 累计)。
        static let income = "user/userInvite/inviteIncomeList"
        /// 填写邀请码(`inviteCode`)。
        static let saveData = "user/userInvite/saveData"
    }
}

enum InviteService {

    static func fetchAccount() async throws -> InviteAccount {
        let raw = try await APIClient.shared.request(
            Endpoint(path: API.Invite.detail),
            as: JSONObject.self
        )
        return InviteAccount(raw)
    }

    static func fetchUsers(type: InviteTimeType,
                           page: Int,
                           pageSize: Int = 10) async throws -> (items: [InviteUserRow], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.Invite.users,
                     parameters: Endpoint.params(
                        ("type", type.rawValue),
                        ("pageNum", page),
                        ("pageSize", pageSize)
                     )),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(InviteUserRow.init), result.count)
    }

    static func fetchIncome(type: InviteTimeType,
                            page: Int,
                            pageSize: Int = 10) async throws -> (items: [InviteIncomeRow], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.Invite.income,
                     parameters: Endpoint.params(
                        ("type", type.rawValue),
                        ("pageNum", page),
                        ("pageSize", pageSize)
                     )),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(InviteIncomeRow.init), result.count)
    }

    /// 邀请宣传图:后端 `banner/list` 的 place=4(安卓 `InviteFriendNewActivity`)。
    static func fetchShareBanners() async throws -> [String] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Live.banners,
                     method: .get,
                     parameters: Endpoint.params(("place", 4)),
                     requiresAuth: false),
            as: JSONArrayPayload.self
        )
        return payload.items.compactMap { $0.string("image", "imgUrl", "url") }
    }

    /// 邀请规则链接(config/queryConfig?configGroup=protocol&configName=invitationRules,
    /// 安卓 AgreementUtils.getConfig(..., "邀请规则", 24) 用的同一个配置项)。
    static func fetchRuleURL() async throws -> URL? {
        let raw = try await APIClient.shared.request(
            Endpoint(path: API.Config.query,
                     method: .get,
                     parameters: Endpoint.params(
                        ("configGroup", "protocol"),
                        ("configName", "invitationRules")
                     )),
            as: JSONObject.self
        )
        guard let text = raw.string("configValue"), let url = URL(string: text) else {
            return nil
        }
        return url
    }

    static func saveInviteCode(_ code: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Invite.saveData,
                     parameters: Endpoint.params(("inviteCode", code)))
        )
    }
}
