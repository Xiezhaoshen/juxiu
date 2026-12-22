import Foundation

/// 公会管理员(`UnionUserVo` 里 identity=2 的成员)。
struct GuildManager: Equatable {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var userId: String { raw.string("userId", "id") ?? "" }
    var nickname: String { raw.string("nickname", "nickName", "userName") ?? "用户" }
    var avatar: String? { raw.string("userAvatar", "userImage", "avatar", "headImg") }
    var showId: String? { raw.string("showId") }
}

extension GuildService {

    /// 管理员列表(`POST union/unionUser/unionManagerList`)。
    static func fetchManagers(unionId: String,
                              pageSize: Int = 100) async throws -> [GuildManager] {
        let page = try await APIClient.shared.request(
            Endpoint(
                path: API.Guild.managers,
                method: .post,
                parameters: Endpoint.params(
                    ("pageNum", 1),
                    ("pageSize", pageSize),
                    ("unionId", unionId)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return page.items.map(GuildManager.init)
    }

    /// 设为管理员(`unionId` + `toUserId`)。
    static func setManager(unionId: String, toUserId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Guild.setManager,
                method: .post,
                parameters: Endpoint.params(
                    ("unionId", unionId),
                    ("toUserId", toUserId)
                )
            )
        )
    }

    /// 取消管理员(`unionId` + `toUserId`)。
    static func cancelManager(unionId: String, toUserId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Guild.cancelManager,
                method: .post,
                parameters: Endpoint.params(
                    ("unionId", unionId),
                    ("toUserId", toUserId)
                )
            )
        )
    }
}
