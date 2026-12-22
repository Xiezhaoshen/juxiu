import Foundation

/// 公会(后端仍叫 `union`,界面文案叫「公会/家族」)。
///
/// 对应表 `zb_union` 与接口 `union/union/unionList`、`union/union/detail`。
struct Guild {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "unionId") ?? "" }
    var name: String { raw.string("name", "unionName") ?? "未命名公会" }
    var avatar: String? { raw.string("avatar", "image", "logo") }
    var intro: String? { raw.string("intro", "description", "desc") }
    var showId: String? { raw.string("showId") }
    /// 会长昵称
    var linkman: String? { raw.string("linkman", "leaderName", "userName") }
    /// 联系方式
    var contactWay: String? { raw.string("contactWay", "contact") }

    /// 成员数 / 主播数 / 房间数
    var memberCount: Int { raw.int("userNum", "memberCount") ?? 0 }
    var anchorCount: Int { raw.int("anchorNum", "anchorCount") ?? 0 }
    var roomCount: Int { raw.int("directNum", "roomCount") ?? 0 }

    /// 公会抽成比例(百分数)
    var incomeRatio: Double { raw.double("incomeRatio") ?? 0 }
    /// 结算方式:0 对私 / 1 对公
    var routType: Int { raw.int("routType") ?? 0 }
    var isPublicAccount: Bool { routType == 1 }

    /// 周期流水
    var dayIncome: Double { raw.double("dayIncomeNum") ?? 0 }
    var weekIncome: Double { raw.double("weekIncomeNum") ?? 0 }
    var monthIncome: Double { raw.double("monthIncomeNum") ?? 0 }
    var totalIncome: Double { raw.double("allIncomeNum") ?? 0 }

    /// 当前用户是否已加入
    /// 后端 `Union.isJoin` 是「是否允许申请加入」,不是「我是否已入会」。
    var isJoinAllowed: Bool { raw.bool("isJoin") ?? false }

    /// 当前用户的申请状态:0 未申请 / 1 申请中 / 2 已加入。
    /// 取自后端 `UnionVo/UnionDetail.userStatus`。
    var userStatus: Int { raw.int("userStatus", "user_status") ?? 0 }

    var isJoined: Bool { userStatus == 2 }

    /// 当前用户在该公会的角色。0 会长 / 1 管理 / 其他成员。
    /// 用于决定是否显示「公会管理」入口 —— 但**真正的权限校验在后端**,
    /// 客户端只负责不给普通成员看到一个点了会被拒的按钮。
    var myRole: GuildMember.Role? {
        guard let identity = raw.int("userIdentity", "identity", "role") else { return nil }
        switch identity {
        case 0: return .president
        case 1: return .admin
        default: return .member
        }
    }

    var canManage: Bool {
        myRole == .president || myRole == .admin
    }

    /// 审核状态。
    ///
    /// 注意:`status` 字段缺失时**不能默认成 0**(0 是「审核中」),
    /// 那会把「从未申请」误判成「审核中」。必须显式判空 → `.none`。
    var status: Status {
        guard let value = raw.int("status") else { return .none }
        return Status(rawValue: value) ?? .none
    }

    /// 审核未通过时的原因(后端 `refusal_cause`)
    var refusalCause: String? {
        let value = raw.string("refusalCause", "refusal_cause", "refuseCause")
        return (value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : value
    }

    /// 审核状态文案(用于「我的申请」页)
    var applyStatusText: String {
        switch status {
        case .none: return "未提交申请"
        case .reviewing: return "审核中"
        case .approved: return "审核通过"
        case .rejected: return "审核未通过"
        }
    }

    /// 审核状态说明
    var applyStatusDetail: String {
        switch status {
        case .none:
            return "你还没有提交过公会创建申请。"
        case .reviewing:
            return "申请已提交,正在人工审核。审核期间可以正常使用其他功能。"
        case .approved:
            return "公会已创建成功,现在可以邀请主播加入。"
        case .rejected:
            return refusalCause ?? "申请未通过,你可以修改资料后重新提交。"
        }
    }

    /// 是否允许重新提交
    var canReapply: Bool { status == .rejected || status == .none }

    enum Status: Int {
        /// 未申请 / 无状态
        case none = -1
        /// 审核中
        case reviewing = 0
        /// 已通过
        case approved = 1
        /// 已拒绝
        case rejected = 2
    }

    // MARK: - 展示

    /// 结算方式文案。对公结算意味着走对公账户 + 发票,主播个人看不到实时到账。
    var settlementText: String {
        isPublicAccount ? "对公结算(月结)" : "对私结算(实时分账)"
    }

    var statusText: String {
        switch status {
        case .none: return ""
        case .reviewing: return "审核中"
        case .approved: return "已通过"
        case .rejected: return "未通过"
        }
    }

    /// 入会门槛说明。
    ///
    /// 后端开播校验里有「必须在公会」的硬限制(`RestDirectSeedingController` 第 163 行),
    /// 所以这个提示对主播很关键 —— 不加公会是开不了播的。
    var joinHint: String {
        if isJoined { return "已在本公会" }
        if !isJoinAllowed { return "当前暂不允许加入" }
        return "加入公会后可开播"
    }
}

/// 公会成员。
struct GuildMember {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var userId: String { raw.string("userId", "user_id") ?? "" }
    var nickname: String { raw.string("nickname", "nickName") ?? "成员" }
    var avatar: String? { raw.string("userAvatar", "userImage", "avatar", "headImg") }
    var isAnchor: Bool { raw.bool("isAnchor", "isShow") ?? false }

    /// 角色:会长 / 管理 / 主播 / 成员
    var role: Role {
        if let identity = raw.int("userIdentity", "identity", "role") {
            switch identity {
            case 0: return .president
            case 1: return .admin
            default: break
            }
        }
        if let role = raw.string("roleName", "role") {
            if role.contains("会长") || role.lowercased().contains("president") { return .president }
            if role.contains("管理") || role.lowercased().contains("admin") { return .admin }
        }
        return isAnchor ? .anchor : .member
    }

    enum Role: Equatable {
        case president
        case admin
        case anchor
        case member

        var title: String? {
            switch self {
            case .president: return "会长"
            case .admin: return "管理"
            case .anchor: return "主播"
            case .member: return nil
            }
        }

        /// 排序权重:会长 > 管理 > 主播 > 成员
        var weight: Int {
            switch self {
            case .president: return 0
            case .admin: return 1
            case .anchor: return 2
            case .member: return 3
            }
        }
    }
}

/// 公会服务。
enum GuildService {

    /// 公会列表。
    ///
    /// 参数名以 `RestUnionController.unionList(keyword, sortType, sortWay)` 为准:
    /// - `keyword` 不是 `name`(后者是成员搜索用的)
    /// - `sortType` 0 默认 / 1 创建时间 / 2 人气值
    /// - `sortWay` 1 正序 / 2 倒序
    static func fetchList(pageNum: Int = 1,
                          pageSize: Int = 20,
                          keyword: String? = nil,
                          sortType: Int = 0,
                          sortWay: Int = 2) async throws -> [Guild] {
        var params: [String: String] = [
            "pageNum": "\(pageNum)",
            "pageSize": "\(pageSize)",
            "sortType": "\(sortType)",
            "sortWay": "\(sortWay)"
        ]
        if let keyword, !keyword.isEmpty {
            params["keyword"] = keyword
        }

        let page = try await APIClient.shared.request(
            Endpoint(path: API.Guild.list, method: .get, parameters: params),
            as: PageResult<JSONObject>.self
        )
        return page.items.map(Guild.init)
    }

    /// 公会详情。
    ///
    /// 后端签名是 `detail(String unionId)` —— **参数名是 `unionId` 不是 `id`**。
    /// 传错的表现是接口返回成功但数据为空,很难查。
    static func fetchDetail(id: String) async throws -> Guild? {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(path: API.Guild.detail, method: .get, parameters: Endpoint.params(("unionId", id))),
            as: JSONObject.self
        )
        guard let raw, !raw.isEmpty else { return nil }
        return Guild(raw)
    }

    /// 申请加入。
    ///
    /// 后端签名是 `joinUnionApply(unionId)` —— **没有 `reason` 参数**。
    /// 原来传了会被静默忽略,不如不传,免得以后有人以为理由能生效。
    static func applyJoin(unionId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Guild.joinApply,
                     parameters: Endpoint.params(("unionId", unionId)))
        )
    }

    // MARK: - 公会设置 / 成员管理

    static func setIntro(unionId: String, intro: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Guild.updateIntro,
                     parameters: Endpoint.params(("unionId", unionId), ("intro", intro)))
        )
    }

    static func setAvatar(unionId: String, avatar: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Guild.setAvatar,
                     parameters: Endpoint.params(("unionId", unionId), ("avatar", avatar)))
        )
    }

    static func setJoinAllowed(unionId: String, allowed: Bool) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Guild.setIsJoin,
                     parameters: Endpoint.params(
                        ("unionId", unionId),
                        ("isJoin", allowed ? 1 : 0)
                     ))
        )
    }

    /// 移除成员(会长/管理员)。
    static func removeMember(unionId: String, userId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Guild.removeMember,
                     parameters: Endpoint.params(
                        ("unionId", unionId),
                        ("toUserId", userId)
                     ))
        )
    }

    /// 邀请好友加入公会。
    static func inviteMember(unionId: String, userId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Guild.invite,
                     parameters: Endpoint.params(
                        ("unionId", unionId),
                        ("toUserId", userId)
                     ))
        )
    }

    /// 可邀请的好友列表(`user/userFollowersFans/friendList` POST)。
    static func fetchFriends(pageNum: Int = 1,
                             pageSize: Int = 50) async throws -> [SearchUser] {
        let page = try await APIClient.shared.request(
            Endpoint(
                path: "user/userFollowersFans/friendList",
                method: .post,
                parameters: Endpoint.params(
                    ("pageNum", pageNum),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return page.items.map(SearchUser.init)
    }

    // 注:成员列表统一走 `fetchApplications(tab: .members)`,
    // 原来另有一个 `fetchMembers` 做同样的事且无人调用,已删除。
}
