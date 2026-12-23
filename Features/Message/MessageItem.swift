import Foundation

/// 消息条目。
///
/// 三个来源的字段名不完全一致:
/// - 私信会话 `message/Message/homeMsgList`
/// - 互动消息 `message/interactMessageList`
/// - 系统消息 `message/systemList`
///
/// 共同语义是「标题 + 内容 + 时间 + 是否已读」,差异用多候选 key 吸收。
struct MessageItem {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "messageId") ?? "" }
    var title: String {
        raw.string("title", "name", "messageTitle", "nickname") ?? "通知"
    }
    var content: String {
        raw.string("content", "message", "desc", "text") ?? ""
    }
    var time: String {
        raw.string("createTime", "sendTime", "time") ?? ""
    }
    /// 发送方头像。
    ///
    /// 互动消息(`UserInteractVO`)同时有 `avatar`(用户头像)和 `imgUrl`(被互动内容图),
    /// 头像优先生效,与 Android `InteractionMessageAdapter` 一致;
    /// 系统消息没有 `avatar`,继续回退到 `imgUrl`。
    var avatar: String? { raw.string("avatar", "userImage", "imgUrl", "image") }
    /// 是否已读。后端用 `isRead` / `status` 两种写法。
    var isRead: Bool {
        if let value = raw.bool("isRead", "read") { return value }
        if let status = raw.int("status") { return status == 1 }
        return true    // 缺字段时不显示红点,避免满屏红点
    }
    /// 未读数(会话聚合时有)
    var unreadCount: Int { raw.int("unreadNum", "noReadNum", "count") ?? (isRead ? 0 : 1) }

    /// 跳转类型与资源,点进去开详情/直播间
    var skipType: Int? { raw.int("skipType", "skip_type") }
    var skipResourceId: String? { raw.string("skipResourceId", "skip_resource_id") }

    // MARK: - 互动消息点击(对齐安卓 `InteractionMessageActivity`)

    /// `UserInteractVO.type`:3/4 赞 / 5 评论。
    var type: Int { raw.int("type") ?? 0 }
    /// 互动发起人的用户 ID。
    var senderId: String { raw.string("userId", "sendUserId", "user_id") ?? "" }
    /// 被互动的资源 ID(动态 ID)。
    var resourceId: String? { raw.string("resourceId", "skipResourceId") }
    /// 动态是否已被删除(`postDelFlag == 1` 时提示「该动态已删除」)。
    var isPostDeleted: Bool { (raw.int("postDelFlag", "post_del_flag") ?? 0) == 1 }

    /// 右侧时间:今天的消息只显示 `HH:mm`,更早的显示日期
    /// 列表里的时间文案:今天显示 `HH:mm`,昨天显示「昨天」,更早显示 `MM-dd`。
    ///
    /// `now` 必须真的参与计算 —— 早先这里用 `calendar.isDateInToday(date)`,
    /// 那永远是拿系统当前时间去比,传进来的 `now` 等于没用。
    /// 后果:测试传固定 `now` 也测不出问题(当天恰好一致),换一天就全红。
    func displayTime(now: Date = Date()) -> String {
        guard let date = DynamicPost.parse(time) else { return "" }

        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")

        // 按「日历天」算差值,不用 24 小时,避免跨时区/夏令时误判
        let from = calendar.startOfDay(for: date)
        let to = calendar.startOfDay(for: now)
        let dayDiff = calendar.dateComponents([.day], from: from, to: to).day ?? 0

        switch dayDiff {
        case 0:
            formatter.dateFormat = "HH:mm"
        case 1:
            return "昨天"
        default:
            formatter.dateFormat = "MM-dd"
        }
        return formatter.string(from: date)
    }
}

/// 消息分类。
///
/// **没有「私信」这一类**:后端 App 端没有会话列表接口
/// (`message/Message/homeMsgList` 不存在),私信会话直接读腾讯 IM 的会话列表,
/// 入口在消息页顶部的「私信」。
enum MessageCategory: Int, CaseIterable {
    case interaction = 0
    case system = 1

    var title: String {
        switch self {
        case .interaction: return "互动"
        case .system: return "系统"
        }
    }

    var path: String {
        switch self {
        case .interaction: return API.Message.interactionList
        case .system: return API.Message.systemList
        }
    }
}

/// 消息服务。
enum MessageService {

    /// 每页条数(与安卓 `BaseRequestApi.PAGE_SIZE` 对齐)。
    static let defaultPageSize = 20

    /// 拉取某个分类的消息。
    ///
    /// 两个接口都支持分页:
    /// - `interactMessageList(pageNum, pageSize)`
    /// - `systemList(msgType, pageNum, pageSize)`
    static func fetch(category: MessageCategory,
                      page: Int = 1,
                      pageSize: Int = MessageService.defaultPageSize) async throws -> (items: [MessageItem], total: Int) {
        var parameters = Endpoint.params(
            ("pageNum", page),
            ("pageSize", pageSize)
        )
        if category == .system {
            parameters["msgType"] = "0"
        }
        let result = try await APIClient.shared.request(
            Endpoint(path: category.path, parameters: parameters),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(MessageItem.init), result.count)
    }

    /// 全部标记已读。后端 `readAll()` 无参数。
    static func markAllRead() async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Message.readAll)
        )
    }
}
