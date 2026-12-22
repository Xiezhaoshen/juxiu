import Foundation

extension API {
    /// 社交关系 / 他人主页。
    ///
    /// 路径逐一对照后端 Java Controller:
    /// - `RestUserExtendController`:`otherUserCenter` / `friendApplyList` /
    ///   `bestFriendBy` / `patListBy` / `handListBy`
    /// - `RestUserFollowersFansController`:`attentionList` / `fansList` / `friendList`
    /// - `RestUserVisitLogController`:`myVisitList`
    /// - `RestGoodsController`:`bestAudit`
    ///
    /// 关注/取关复用已有的 `SocialService`(同一个 Controller)。
    enum Social {
        /// 他人主页(含自己) → `toUserId`(+ 可选 `directId`)
        static let otherCenter = "user/userExtend/otherUserCenter"

        /// 关注列表 → `toUserId` + 分页
        static let attentionList = "user/userFollowersFans/attentionList"
        /// 粉丝列表 → `toUserId` + 分页
        static let fansList = "user/userFollowersFans/fansList"
        /// 互关好友列表 → 分页 + `keyword`(后台参数名不是 `name`)
        static let friendList = "user/userFollowersFans/friendList"
        /// 我的访客 → 分页
        static let visitList = "user/userVisitLog/myVisitList"

        /// 挚友申请列表 → `type`(1 收到 / 2 发出) + 分页
        static let friendApplyList = "user/userExtend/friendApplyList"
        /// 挚友关系卡 → `toUserId`
        static let bestFriendBy = "user/userExtend/bestFriendBy"
        /// 拍拍关系 → `toUserId` + 分页
        static let patListBy = "user/userExtend/patListBy"
        /// 牵手关系 → `toUserId` + 分页
        static let handListBy = "user/userExtend/handListBy"

        /// 挚友申请审核 → `bestFriendId` + `status`(1 同意 / 2 拒绝)
        static let bestAudit = "goods/goods/bestAudit"

        /// 指定用户的挚友解除状态 → `toUserId`
        static let relieveStatus = "user/userBestFriendRelieve/relieveStatus"
        /// 申请解除挚友关系 → `toUserId`
        static let addRelieve = "user/userBestFriendRelieve/addRelieve"
        /// 取消解除挚友关系 → `toUserId`
        static let deleteRelieve = "user/userBestFriendRelieve/deleteRelieve"
    }
}

enum SocialRelationsService {

    static let defaultPageSize = 20

    // MARK: - 他人主页

    static func fetchProfile(userId: String) async throws -> SocialProfileSnapshot {
        let raw = try await APIClient.shared.request(
            Endpoint(
                path: API.Social.otherCenter,
                method: .get,
                parameters: Endpoint.params(("toUserId", userId))
            ),
            as: JSONObject.self
        )
        return SocialProfileSnapshot(raw)
    }

    // MARK: - 关注 / 粉丝

    static func fetchAttention(mode: SocialAttentionMode,
                               ownerUserId: String,
                               page: Int,
                               pageSize: Int = defaultPageSize) async throws -> (items: [SocialUser], total: Int) {
        let path: String
        switch mode {
        case .following:
            path = API.Social.attentionList
        case .fans:
            path = API.Social.fansList
        }

        let result = try await APIClient.shared.request(
            Endpoint(
                path: path,
                parameters: Endpoint.params(
                    ("toUserId", ownerUserId),
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(SocialUser.init), result.count)
    }

    // MARK: - 访客

    static func fetchVisitors(page: Int,
                              pageSize: Int = defaultPageSize) async throws -> (items: [SocialUser], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.Social.visitList,
                method: .get,
                parameters: Endpoint.params(
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(SocialUser.init), result.count)
    }

    // MARK: - 互关好友搜索

    /// 对应 Android `SearchFriendsMessageActivity`。
    ///
    /// Android 传的是 `name`,但 `RestUserFollowersFansController.friendList`
    /// 声明的是 `keyword`;这里按后端签名传 `keyword`,避免静默失效。
    static func searchFriends(keyword: String,
                              page: Int,
                              pageSize: Int = defaultPageSize) async throws -> (items: [SocialUser], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.Social.friendList,
                parameters: Endpoint.params(
                    ("keyword", keyword),
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(SocialUser.init), result.count)
    }

    // MARK: - 挚友申请

    static func fetchFriendApplies(type: FriendApplyListType,
                                   page: Int,
                                   pageSize: Int = defaultPageSize) async throws -> (items: [FriendApplyItem], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.Social.friendApplyList,
                parameters: Endpoint.params(
                    ("type", type.rawValue),
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(FriendApplyItem.init), result.count)
    }

    /// 审核挚友申请。`status`:1 同意,2 拒绝。
    static func auditFriendApply(bestFriendId: String, status: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Social.bestAudit,
                method: .get,
                parameters: Endpoint.params(
                    ("bestFriendId", bestFriendId),
                    ("status", status)
                )
            )
        )
    }

    // MARK: - 挚友 / 拍拍 / 牵手

    static func fetchBestFriend(userId: String) async throws -> BestFriendSnapshot {
        let raw = try await APIClient.shared.request(
            Endpoint(
                path: API.Social.bestFriendBy,
                method: .get,
                parameters: Endpoint.params(("toUserId", userId))
            ),
            as: JSONObject.self
        )
        return BestFriendSnapshot(raw)
    }

    // MARK: - 挚友解除

    /// 查询与指定用户的挚友解除状态。
    /// `status`:0 无挚友关系 / 1 挚友(可申请解除) / 2 解除冷静期(可取消解除)。
    static func fetchBestFriendRelieveStatus(userId: String) async throws -> BestFriendRelieveStatus {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.Social.relieveStatus,
                method: .get,
                parameters: Endpoint.params(("toUserId", userId))
            ),
            as: JSONObject.self
        )
        return BestFriendRelieveStatus(raw ?? JSONObject([:]))
    }

    /// 申请解除挚友关系(进入 2 小时冷静期)。
    static func addBestFriendRelieve(userId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Social.addRelieve,
                method: .post,
                parameters: Endpoint.params(("toUserId", userId))
            )
        )
    }

    /// 取消解除挚友关系。
    static func deleteBestFriendRelieve(userId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Social.deleteRelieve,
                method: .post,
                parameters: Endpoint.params(("toUserId", userId))
            )
        )
    }

    static func fetchPatRelations(userId: String,
                                  page: Int = 1,
                                  pageSize: Int = defaultPageSize) async throws -> [SocialPatRelation] {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.Social.patListBy,
                method: .get,
                parameters: Endpoint.params(
                    ("toUserId", userId),
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return result.items.map(SocialPatRelation.init)
    }

    static func fetchHandRelations(userId: String,
                                   page: Int = 1,
                                   pageSize: Int = defaultPageSize) async throws -> [SocialPatRelation] {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.Social.handListBy,
                method: .get,
                parameters: Endpoint.params(
                    ("toUserId", userId),
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return result.items.map(SocialPatRelation.init)
    }
}
