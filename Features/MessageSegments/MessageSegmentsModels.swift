import Foundation

extension API {
    /// 消息分段(收到的赞 / 收到评论)。
    ///
    /// 后端 `RestMessageController.interactMessageList` 返回全部互动消息
    /// (`zb_message.type > 1`),没有按 type 过滤的参数;客户端拉回后按
    /// `UserInteractVO.type` 过滤:
    /// - 3 / 4 赞消息(实体注释:3 赞评论,4 赞动态;VO 注释:3 谁喜欢我,4 赞我的)
    /// - 5 评论我的
    ///
    /// 后端没有「收藏消息」和「新增关注消息」类型;Android 的
    /// `message/queryUserMessage` 在本套后端也不存在。
    enum MessageSegments {
        static let interactionList = "message/interactMessageList"
    }
}

/// 可独立进入的消息分段。
///
/// 只包含后端真实存在的两个语义:
/// - `likes` = type 3 / 4(赞评论 / 赞动态,后端两处注释口径略有差异)
/// - `comments` = type 5 评论我的
///
/// 「收藏」没有对应的 `UserInteractVO.type`;「新增关注」在 Android 走
/// `message/queryUserMessage`,后端无此路径。两者都在报告中列为阻塞。
enum MessageSegmentKind: Int, CaseIterable {
    case likes = 4
    case comments = 5

    /// 归到该分段的 `zb_message.type` 集合。
    var messageTypes: [Int] {
        switch self {
        case .likes: return [3, 4]
        case .comments: return [5]
        }
    }

    var title: String {
        switch self {
        case .likes: return "收到的赞"
        case .comments: return "收到评论"
        }
    }

    var emptyText: String {
        switch self {
        case .likes: return "还没有收到赞"
        case .comments: return "还没有收到评论"
        }
    }
}

/// `UserInteractVO` 的一行。
///
/// 后端字段:`id / type / content / skipResourceContent / createData /
/// nickname / avatar / userId / skipType / skipResourceId` 等。
struct MessageSegmentItem {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "messageId") ?? "" }
    var type: Int { raw.int("type") ?? 0 }
    var senderId: String { raw.string("userId", "user_id", "sendUserId") ?? "" }
    var senderName: String { raw.string("nickname", "userName", "nickName") ?? "用户" }
    var avatar: String? { raw.string("avatar", "userAvatar", "image", "imgUrl") }
    /// 被互动资源 ID(动态 ID)。
    var resourceId: String? { raw.string("resourceId", "skipResourceId") }

    /// 互动文案(如「赞了你的动态」)与跳转资源内容(如动态正文)。
    var text: String {
        let content = raw.string("content", "subtitle", "message") ?? ""
        let resource = raw.string("skipResourceContent", "resourceContent") ?? ""
        if !content.isEmpty, !resource.isEmpty {
            return "\(content)：\(resource)"
        }
        if !content.isEmpty { return content }
        if !resource.isEmpty { return resource }
        return "互动消息"
    }

    var time: String {
        raw.string("createData", "createTime", "create_time", "time") ?? ""
    }

    var displayTime: String {
        String(time.prefix(19))
    }
}

enum MessageSegmentsService {

    /// 每页条数。接口本身支持分页;过滤放在客户端,
    /// 所以逐页拉取直到没有下一页,避免「某页恰好没有该类型」时漏数据。
    static let pageSize = 50
    /// 安全上限,防止后端总条数异常导致无限翻页。
    static let maxPages = 10

    /// 拉取该分段的全部消息。
    static func fetch(kind: MessageSegmentKind) async throws -> [MessageSegmentItem] {
        var result: [MessageSegmentItem] = []
        var page = 1
        while page <= Self.maxPages {
            let payload = try await APIClient.shared.request(
                Endpoint(
                    path: API.MessageSegments.interactionList,
                    parameters: Endpoint.params(
                        ("pageNum", page),
                        ("pageSize", Self.pageSize)
                    )
                ),
                as: PageResult<JSONObject>.self
            )
            let items = payload.items.map(MessageSegmentItem.init)
            result.append(contentsOf: filter(items, for: kind))
            if items.count < Self.pageSize || page * Self.pageSize >= payload.count {
                break
            }
            page += 1
        }
        return result
    }

    /// 纯函数过滤,便于单测确认不会把其他互动类型混进对应分段。
    static func filter(_ items: [MessageSegmentItem], for kind: MessageSegmentKind) -> [MessageSegmentItem] {
        items.filter { kind.messageTypes.contains($0.type) }
    }
}
