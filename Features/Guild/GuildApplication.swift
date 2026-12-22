import Foundation

/// 公会审批申请。
///
/// 三个列表共用这个模型(字段高度重合):
/// - 加入申请 `union/unionUser/joinUserList`
/// - 退会申请 `union/unionUserExit/outUserList`
/// - 成员列表 `union/unionUser/unionUserList`
///
/// 审批接口 `unionHandle` / `unionExitHandle` 的参数是
/// `id` + `status` + `refusalCause`,其中 **status 是 1 同意 / 2 拒绝** ——
/// 不是常见的 0/1。这种「枚举从 1 开始且用 2 表示拒绝」的约定
/// 是最容易写反的地方,所以单独建模并测试。
struct GuildApplication {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    /// 申请记录 ID(`unionHandle` 的 `id` 参数)
    var id: String { raw.string("id", "applyId", "unionUserId") ?? "" }
    var userId: String { raw.string("userId", "user_id") ?? "" }
    var nickname: String { raw.string("nickname", "nickName", "userName") ?? "用户" }
    var avatar: String? { raw.string("userAvatar", "userImage", "avatar", "headImg") }
    var showId: String? { raw.string("showId") }
    /// 申请理由
    var reason: String? { raw.string("reason", "content", "remark") }
    var applyTime: String { raw.string("createTime", "applyTime") ?? "" }

    /// 是否主播
    var isAnchor: Bool { raw.bool("isAnchor", "isShow") ?? false }

    /// 记录状态。注意与审批动作的 `status` 不是一个东西。
    var recordStatus: Int? { raw.int("status") }

    /// 申请人的角色(成员列表里用)
    var role: GuildMember.Role { GuildMember(raw).role }
}

/// 审批动作对应的 `status` 取值。
///
/// **这是后端唯一接受的编码:1 同意 / 2 拒绝。**
/// 写成 0/1 会让「同意」变成「拒绝」——而且接口可能返回成功,
/// 表现为「点了同意但人被拒了」,排查起来极难。
enum GuildApproval: Int {
    case approve = 1
    case reject = 2

    var title: String {
        switch self {
        case .approve: return "同意"
        case .reject: return "拒绝"
        }
    }

    /// 是否必须填写拒绝原因。
    ///
    /// 后端 `refusalCause` 是可选参数,但产品上应当强制——
    /// 拒绝而不给理由是公会和主播之间最常见的矛盾来源。
    var requiresReason: Bool {
        self == .reject
    }
}

/// 公会管理页的区块
enum GuildManageTab: Int, CaseIterable {
    case members
    case joinRequests
    case exitRequests

    var title: String {
        switch self {
        case .members: return "成员"
        case .joinRequests: return "加入申请"
        case .exitRequests: return "退会申请"
        }
    }

    var path: String {
        switch self {
        case .members: return API.Guild.members
        case .joinRequests: return API.Guild.joinRequests
        case .exitRequests: return API.Guild.exitRequests
        }
    }

    /// 审批接口路径。成员列表没有审批动作。
    var handlePath: String? {
        switch self {
        case .members: return nil
        case .joinRequests: return API.Guild.handleJoin
        case .exitRequests: return API.Guild.handleExit
        }
    }
}

// MARK: - 服务扩展

extension GuildService {

    /// 拉某个区块的列表。三个列表字段高度重合,共用一个解析。
    static func fetchApplications(tab: GuildManageTab,
                                  unionId: String,
                                  pageSize: Int = 100) async throws -> [GuildApplication] {
        let page = try await APIClient.shared.request(
            Endpoint(
                path: tab.path,
                parameters: Endpoint.params(
                    ("unionId", unionId),
                    ("pageNum", 1),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return page.items.map(GuildApplication.init)
    }

    /// 审批。
    ///
    /// `status` 只能是 1(同意)或 2(拒绝),由 `GuildApproval` 保证。
    static func handleApplication(path: String,
                                  id: String,
                                  approval: GuildApproval,
                                  refusalCause: String? = nil) async throws {
        var params: [String: String] = [
            "id": id,
            "status": "\(approval.rawValue)"
        ]
        if approval.requiresReason, let refusalCause, !refusalCause.isEmpty {
            params["refusalCause"] = refusalCause
        }

        try await APIClient.shared.requestVoid(
            Endpoint(path: path, parameters: params)
        )
        Log.net("公会审批 id=\(id) status=\(approval.rawValue)")
    }

    /// 申请退会
    static func applyExit(unionId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Guild.exitApply, parameters: Endpoint.params(("unionId", unionId)))
        )
    }

    /// 创建公会。后端 `add(UnionDTO)` —— 七个字段全部必填。
    static func create(form: GuildFormValidator.Form) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Guild.create,
                     parameters: GuildFormValidator.parameters(form))
        )
        Log.net("已提交公会创建申请 name=\(form.name)")
    }

    /// 我的公会审核进度。后端 `applyDetail()` 返回最近一条 Union,
    /// 没提交过时 `data` 为空。
    static func fetchApplyDetail() async throws -> Guild? {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(path: API.Guild.applyDetail, method: .get),
            as: JSONObject.self
        )
        guard let raw, !raw.isEmpty else { return nil }
        return Guild(raw)
    }
}
