import Foundation

extension API {

    /// 消息扩展页用到的接口。
    ///
    /// 路径按现有后端 Controller 核对:
    /// - `message/systemList` = `RestMessageController.systemList`,参数 `msgType`
    ///   (6 公会 / 0 系统)、`pageNum`、`pageSize`
    /// - `union/unionUser/joinUnionInvite` = `RestUnionUserController.joinUnionInvite`,
    ///   参数 `unionId` / `status`,用于处理公会邀请消息
    enum MessageExtras {
        static let systemList = "message/systemList"
        static let joinInviteHandle = "union/unionUser/joinUnionInvite"
    }
}

/// 系统消息 / 公会消息记录。
///
/// 后端 `message/systemList` 返回 `SystemMessageVo`(继承 `Message`),公会和系统
/// 共用同一个接口,由 `msgType` 区分。与 `MessageItem` 不同,这里保留
/// `skipType` / `resourceId` / `skipResourceId` / `applyStatus`,因为公会消息
/// 需要据此显示「同意 / 拒绝」并调用对应的审批接口。
struct GuildMessageItem {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    /// 安卓 `MessageFragment` 入口传 `6`;普通系统消息传 `0`。
    static let guildMsgType = 6
    static let systemMsgType = 0
    static let defaultPageSize = 20

    var id: String { raw.string("id", "messageId") ?? "" }
    var title: String { raw.string("title") ?? "通知" }
    /// 列表副标题(安卓 `item_message` 的 `tv_content`)。
    var subtitle: String { raw.string("subtitle", "content") ?? "" }
    /// 详情正文。安卓详情页取的是 `content`,列表取的是 `subtitle`。
    var content: String { raw.string("content", "subtitle") ?? "" }
    var time: String { raw.string("createTime", "time") ?? "" }
    var imagePath: String? { raw.string("imgUrl", "image") }
    var imageURL: URL? { SupportImageURL.resolve(imagePath) }

    /// 跳转类型:0 无 / 1 公会 / 2 动态(后端 `Message.skipType` 注释)。
    var skipType: Int { raw.int("skipType") ?? 0 }
    /// 公会 id(邀请类消息用它调 `joinUnionInvite`)。
    var resourceId: String { raw.string("resourceId") ?? "" }
    /// 申请记录 id(入会/解约审批用它调 `unionHandle` / `unionExitHandle`)。
    var skipResourceId: String { raw.string("skipResourceId") ?? "" }

    /// 后端 `systemList` 对公会消息 LEFT JOIN `zb_union_user` 后返回的申请状态:
    /// 0 申请中 / 1 已同意 / 2 已拒绝。解约消息可能没有该字段。
    var applyStatus: Int? { raw.int("applyStatus") }

    var isGuildMessage: Bool { skipType == 1 }

    /// 需要打开审批弹窗处理的三类消息。
    enum ActionKind: Equatable {
        /// 公会邀请 → `joinUnionInvite`(参数 `unionId`)
        case joinInvite
        /// 入会申请 → `unionHandle`(参数 `id`)
        case joinRequest
        /// 解约申请 → `unionExitHandle`(参数 `id`)
        case exitRequest
    }

    /// 判定逻辑对齐安卓 `MessageAdapter`:
    /// 只有标题含「申请 / 邀请」且不是「通过 / 未通过 / 已提交 / 解除」
    /// 的结果类消息才显示同意/拒绝按钮。
    var actionKind: ActionKind? {
        guard isGuildMessage else { return nil }
        guard !title.contains("通过"),
              !title.contains("已提交"),
              !title.contains("解除"),
              title.contains("申请") || title.contains("邀请") else {
            return nil
        }
        if title.contains("邀请") { return .joinInvite }
        if title.contains("解约") { return .exitRequest }
        return .joinRequest
    }

    /// 是否还应显示操作按钮。状态 1/2 已处理,不再重复提交。
    var isActionable: Bool {
        guard actionKind != nil else { return false }
        return applyStatus == nil || applyStatus == 0
    }

    /// 状态文案。优先后端 `applyStatus`,缺失时按标题兜底(与安卓一致)。
    var statusText: String? {
        guard isGuildMessage else { return nil }
        switch applyStatus {
        case 1:
            return "已同意"
        case 2:
            return "已拒绝"
        default:
            break
        }

        if title.contains("未通过") || title.contains("拒绝") { return "已拒绝" }
        if title.contains("通过") || title.contains("已同意") { return "已同意" }
        if title.contains("解除") { return "已解除" }
        return nil
    }

    /// 审批确认文案。
    var actionPrompt: String? {
        switch actionKind {
        case .joinInvite:
            return "是否同意该公会邀请？"
        case .joinRequest:
            return "是否同意该入会申请？"
        case .exitRequest:
            return "是否同意该解约申请？"
        case nil:
            return nil
        }
    }
}

/// 公会消息服务。
enum GuildMessageService {

    /// 拉取系统 / 公会消息分页。
    ///
    /// 后端 `systemList` 使用 `startPage()` 分页,所以 `pageNum` / `pageSize`
    /// 是有效的;`msgType=6` 时只返回公会消息,其余值返回系统消息(type 0/1)。
    static func fetchPage(msgType: Int,
                          page: Int,
                          pageSize: Int = GuildMessageItem.defaultPageSize) async throws -> (items: [GuildMessageItem], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.MessageExtras.systemList,
                parameters: Endpoint.params(
                    ("msgType", msgType),
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(GuildMessageItem.init), result.count)
    }

    /// 根据消息类型组装审批请求。
    ///
    /// 这里直接返回请求描述而不是在内部直接发,是为了能在单元测试里锁住
    /// 「邀请用 unionId、申请/解约用 id」这个容易写错的约定。
    static func handleRequest(for item: GuildMessageItem,
                              approval: GuildApproval) -> (path: String, parameters: [String: String])? {
        guard item.isActionable, let kind = item.actionKind else { return nil }
        var parameters = Endpoint.params(("status", approval.rawValue))

        switch kind {
        case .joinInvite:
            guard !item.resourceId.isEmpty else { return nil }
            parameters["unionId"] = item.resourceId
            return (API.MessageExtras.joinInviteHandle, parameters)
        case .joinRequest:
            guard !item.skipResourceId.isEmpty else { return nil }
            parameters["id"] = item.skipResourceId
            return (API.Guild.handleJoin, parameters)
        case .exitRequest:
            guard !item.skipResourceId.isEmpty else { return nil }
            parameters["id"] = item.skipResourceId
            return (API.Guild.handleExit, parameters)
        }
    }

    /// 提交审批。`status` 只能是 1 同意 / 2 拒绝,由 `GuildApproval` 保证。
    static func respond(to item: GuildMessageItem,
                        approval: GuildApproval) async throws {
        guard let request = handleRequest(for: item, approval: approval) else {
            throw APIError.business(code: -1, message: "这条消息当前不能处理")
        }
        try await APIClient.shared.requestVoid(
            Endpoint(path: request.path, parameters: request.parameters)
        )
        Log.net("公会消息审批 id=\(item.id) status=\(approval.rawValue)")
    }
}
