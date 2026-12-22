import Foundation

extension API {

    /// 用户扩展 / 关系 / 安全相关的小接口。
    enum UserExtend {
        static let detail = "user/userExtend/detail"
        static let isChat = "user/userExtend/getUserIsChat"
        static let isClearLevel = "user/userExtend/isClearLevel"
        static let isShowGame = "user/userExtend/isShowGame"
        static let isTeenager = "user/userExtend/isTeenager"
        static let ligatureUsers = "user/userExtend/ligatureUserList"
        static let setDescr = "user/userFollowersFans/setDescr"
        static let removeRelation = "user/userRelation/removeRelation"
        static let directShielding = "user/userShielding/directShieldingList"
        static let forgetPwd = "user/forgetPwd"
        static let bindOpenId = "user/bindOpenId"
        static let bindWxOpenId = "user/userAccount/bindWxOpenId"
        static let clearCharmLevel = "level/levelCharm/clearCharmLevel"
        static let clearWealthLevel = "level/levelWealth/clearWealthLevel"
    }
}

enum UserExtendService {

    /// 查询用户扩展信息(余额、等级、扩展字段)。
    static func fetchDetail(toUserId: String? = nil) async throws -> JSONObject {
        var params: [String: String] = [:]
        if let toUserId, !toUserId.isEmpty { params["toUserId"] = toUserId }
        return try await APIClient.shared.request(
            Endpoint(path: API.UserExtend.detail, method: .get, parameters: params),
            as: JSONObject.self
        )
    }

    /// 是否被禁止私聊。`data` 为 0/1。
    static func isChatBlocked(toUserId: String) async throws -> Bool {
        let value = try await APIClient.shared.request(
            Endpoint(
                path: API.UserExtend.isChat,
                method: .get,
                parameters: Endpoint.params(("toUserId", toUserId))
            ),
            as: FlexibleInt.self
        )
        return value.value == 1
    }

    static func canClearLevel() async throws -> Bool {
        let value = try await APIClient.shared.request(
            Endpoint(path: API.UserExtend.isClearLevel, method: .post),
            as: FlexibleInt.self
        )
        return value.value == 1
    }

    static func isShowGame() async throws -> Bool {
        let value = try await APIClient.shared.request(
            Endpoint(path: API.UserExtend.isShowGame, method: .get),
            as: FlexibleInt.self
        )
        return value.value == 1
    }

    static func isTeenager() async throws -> Bool {
        let value = try await APIClient.shared.request(
            Endpoint(path: API.UserExtend.isTeenager, method: .post),
            as: FlexibleInt.self
        )
        return value.value == 1
    }

    static func fetchLigatureUsers() async throws -> [JSONObject] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(path: API.UserExtend.ligatureUsers, method: .get),
            as: [JSONObject].self
        ) ?? []
        return items
    }

    static func setRemark(followUserId: String, descr: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.UserExtend.setDescr,
                method: .post,
                parameters: Endpoint.params(
                    ("followUserId", followUserId),
                    ("descr", descr)
                )
            )
        )
    }

    static func removeRelation(relationId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.UserExtend.removeRelation,
                method: .get,
                parameters: Endpoint.params(("relationId", relationId))
            )
        )
    }

    static func fetchDirectShielding(roomId: String,
                                     keyword: String = "",
                                     page: Int = 1,
                                     pageSize: Int = 50) async throws -> [JSONObject] {
        var params: [String: String] = [
            "directId": roomId,
            "pageNum": "\(page)",
            "pageSize": "\(pageSize)"
        ]
        if !keyword.isEmpty { params["nickname"] = keyword }
        let result = try await APIClient.shared.request(
            Endpoint(path: API.UserExtend.directShielding, method: .get, parameters: params),
            as: PageResult<JSONObject>.self
        )
        return result.items
    }

    /// 三方账号绑定(`user/bindOpenId`)。需要第三方 SDK 提供的 unionID。
    static func bindOpenId(mobile: String,
                           captcha: String,
                           platform: String,
                           unionID: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.UserExtend.bindOpenId,
                method: .post,
                parameters: Endpoint.params(
                    ("mobile", mobile),
                    ("captcha", captcha),
                    ("event", LoginService.SmsEvent.bindThird.rawValue),
                    ("platform", platform),
                    ("unionID", unionID)
                ),
                requiresAuth: false
            )
        )
    }

    /// 绑定微信账号(`user/userAccount/bindWxOpenId`)。需要微信 SDK 返回 openId。
    static func bindWxOpenId(openId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.UserExtend.bindWxOpenId,
                method: .post,
                parameters: Endpoint.params(("openId", openId))
            )
        )
    }

    static func resetPassword(mobile: String, captcha: String, password: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.UserExtend.forgetPwd,
                method: .post,
                parameters: Endpoint.params(
                    ("mobile", mobile),
                    ("captcha", captcha),
                    ("event", LoginService.SmsEvent.forget.rawValue),
                    ("password", password)
                ),
                requiresAuth: false
            )
        )
    }

    static func clearLevel(kind: LevelService.Kind) async throws {
        let path = kind == .wealth
            ? API.UserExtend.clearWealthLevel
            : API.UserExtend.clearCharmLevel
        try await APIClient.shared.requestVoid(
            Endpoint(path: path, method: .get)
        )
    }
}
