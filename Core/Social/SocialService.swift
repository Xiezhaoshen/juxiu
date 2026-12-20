import Foundation

/// 社交关系服务:关注 / 取关。
///
/// 参数逐条对齐 Android `LiveVideoPresenter`:
/// `user/userFollowersFans/addAttention` → `followUserId` + `directId`
///
/// `directId` 带上是有意义的:后端用它把「在哪个房间关注的」记下来,
/// 用于后续的「你可能感兴趣」推荐。所以从直播间里关注和从个人主页关注
/// 传的参数不同,后者传空即可。
enum SocialService {

    /// 关注。
    static func follow(userId: String, roomId: String? = nil) async throws {
        guard !userId.isEmpty else {
            throw APIError.business(code: -1, message: "缺少用户 ID")
        }

        var params: [String: String] = ["followUserId": userId]
        if let roomId, !roomId.isEmpty {
            params["directId"] = roomId
        }

        try await APIClient.shared.requestVoid(
            Endpoint(path: "user/userFollowersFans/addAttention", parameters: params)
        )
        Log.net("已关注 \(userId)")
    }

    /// 取关。
    ///
    /// 后端签名是 `cancelAttention(followUserId)` —— **只有这一个参数**。
    /// 关注(`addAttention`)才有 `directId`(用于记录在哪个房间关注的),
    /// 取关时多传会被忽略,但没必要传。
    static func unfollow(userId: String) async throws {
        guard !userId.isEmpty else {
            throw APIError.business(code: -1, message: "缺少用户 ID")
        }

        try await APIClient.shared.requestVoid(
            Endpoint(path: "user/userFollowersFans/cancelAttention",
                     parameters: Endpoint.params(("followUserId", userId)))
        )
        Log.net("已取关 \(userId)")
    }

    /// 切换关注状态,返回操作后的状态。
    ///
    /// 做成「同一个入口 + 当前状态」而不是两个方法,是为了让调用方
    /// 不用自己维护两个分支 —— 秀场里关注按钮的位置很显眼,逻辑写歪就是高频 bug。
    static func toggleFollow(userId: String,
                             currentlyFollowing: Bool,
                             roomId: String? = nil) async throws -> Bool {
        if currentlyFollowing {
            // 取关不带 roomId(后端不接受)
            try await unfollow(userId: userId)
            return false
        } else {
            try await follow(userId: userId, roomId: roomId)
            return true
        }
    }
}
