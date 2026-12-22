import Foundation

/// 动态评论。
///
/// 对应表 `zb_dynamic_comment`,接口 `dynamic/dynamicComment/list(resourceId)`。
struct DynamicComment {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "commentId") ?? "" }
    var userId: String { raw.string("userId", "user_id") ?? "" }
    var nickname: String { raw.string("nickname", "nickName", "userName") ?? "用户" }
    var avatar: String? { raw.string("userAvatar", "userImage", "avatar", "headImg") }
    var content: String { raw.string("content", "text") ?? "" }
    var createTime: String { raw.string("createTime", "create_time") ?? "" }

    /// 回复数。主评论列表里可能是 `commentNum` / `replyNum`,回复项里是 `num`。
    var replyCount: Int { raw.int("replyNum", "commentNum", "num") ?? 0 }

    /// 是否作者本人发的(用于「作者」角标)。由调用方注入。
    var isAuthor: Bool = false

    var relativeTime: String { DynamicPost.relativeTime(from: createTime) }

    /// 展示文本。空内容不该渲染成空白行。
    var displayContent: String {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "[空评论]" : trimmed
    }
}

/// 评论回复(`ReplyVO` / `UserCommentVO.list`)。
///
/// 线上 `queryCommentReply` 返回 `UserCommentVO`,回复在 `list` 里;
/// 安卓旧的 `DynamicCommentBean` 用的是 `rows`。这里两种都兼容。
struct DynamicReply {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("commentId", "id") ?? "" }
    var userId: String { raw.string("userId", "user_id") ?? "" }
    var nickname: String { raw.string("nickName", "userNickName", "nickname", "userName") ?? "用户" }
    var avatar: String? { raw.string("userAvatar", "avatar", "userImage", "headImg") }
    var content: String { raw.string("content", "text") ?? "" }
    var createTime: String { raw.string("createTime", "create_time") ?? "" }
    var replyToName: String? { raw.string("replyCommentUserNickName") }

    var relativeTime: String { DynamicPost.relativeTime(from: createTime) }

    var displayContent: String {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "[空回复]" : trimmed
    }
}

/// 评论服务。
enum DynamicCommentService {

    /// 拉评论列表。
    ///
    /// 后端签名 `queryPageList(resourceId)` —— 只有 `resourceId` 一个参数,
    /// **没有分页**。动态的评论量通常不大,一次拉全够用。
    static func fetch(dynamicId: String) async throws -> [DynamicComment] {
        let payload = try await APIClient.shared.request(
            Endpoint(
                path: API.Dynamic.comments, method: .get,
                parameters: Endpoint.params(("resourceId", dynamicId))
            ),
            as: JSONArrayPayload.self
        )
        return payload.items.map(DynamicComment.init)
    }

    /// 发表评论。
    ///
    /// 后端签名 `writeComment(resourceId, content, type)`。
    /// `type` 的含义后端没有注释,按 1(评论动态)传 —— 与动态 id 作为 `resourceId` 一致。
    static func post(dynamicId: String, content: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Dynamic.comment,
                parameters: Endpoint.params(
                    ("resourceId", dynamicId),
                    ("content", content),
                    ("type", 1)
                )
            )
        )
    }

    /// 拉某条评论的回复列表。
    ///
    /// 线上签名 `queryCommentReply(commentId, pageNum, pageSize)`;
    /// 返回 `UserCommentVO`,回复在 `list`;安卓旧包读 `rows`,一并兼容。
    static func fetchReplies(commentId: String,
                             page: Int = 1,
                             pageSize: Int = 10) async throws -> [DynamicReply] {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.Dynamic.commentReplies,
                method: .get,
                parameters: Endpoint.params(
                    ("commentId", commentId),
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: JSONObject.self
        )
        guard let raw else { return [] }
        let items = raw.array("list") ?? raw.array("rows") ?? []
        return items.map(DynamicReply.init)
    }

    /// 写回复。线上签名 `writeReply(commentId, content)`。
    static func postReply(commentId: String, content: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Dynamic.writeReply,
                parameters: Endpoint.params(
                    ("commentId", commentId),
                    ("content", content)
                )
            )
        )
    }

    /// 删除评论。
    ///
    /// 后端签名 `delComment(type, commentId)` —— 注意参数顺序是 `type` 在前。
    static func delete(commentId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: "dynamic/dynamicComment/delComment",
                parameters: Endpoint.params(
                    ("type", 1),
                    ("commentId", commentId)
                )
            )
        )
    }
}

/// 评论输入校验。
///
/// 后端没有写评论长度限制,这里取一个保守值 —— 太长的评论在列表里会把版面撑坏。
enum CommentValidator {

    enum Problem: Equatable {
        case empty
        case tooLong(max: Int)

        var message: String {
            switch self {
            case .empty: return "说点什么吧"
            case let .tooLong(max): return "评论最多 \(max) 个字"
            }
        }
    }

    static let maxLength = 200

    static func validate(_ text: String) -> Problem? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .empty }
        if trimmed.count > maxLength { return .tooLong(max: maxLength) }
        return nil
    }
}
