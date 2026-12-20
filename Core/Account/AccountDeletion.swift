import Foundation

/// 注销申请状态。
///
/// 后端 `zb_user_cancel_apply.status` 的枚举(取自建表语句注释):
/// ```
/// status tinyint(1) COMMENT '状态:0-申请中 1-审核未通过 2-审核通过'
/// ```
///
/// 注意 `RestUserController.cancelApply` 里那段判断:
/// ```java
/// if (apply != null && apply.getStatus() != 1) return fail("请勿重复申请");
/// ```
/// 也就是说**只有「审核未通过」才允许重新申请**,
/// 「申请中」与「审核通过」都会被拦。客户端必须按同样规则控制按钮,
/// 否则用户会看到可点的「申请注销」但每次都被拒。
struct AccountDeletionStatus {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var status: Int? { raw.int("status") }
    var cancelName: String? { raw.string("cancelName", "cancelId") }
    var reason: String? { raw.string("reason") }
    var auditOpinion: String? { raw.string("auditOpinion") }
    var createTime: String? { raw.string("createTime") }

    /// 归一化后的阶段
    var phase: Phase {
        switch status {
        case 0: return .pending
        case 1: return .rejected
        case 2: return .approved
        default: return .none
        }
    }

    enum Phase: Equatable {
        /// 从未申请过
        case none
        /// 审核中
        case pending
        /// 审核未通过(可重新申请)
        case rejected
        /// 审核通过,账号进入冷静期
        case approved
    }

    // MARK: - 规则

    /// 是否可以提交新申请
    var canApply: Bool {
        phase == .none || phase == .rejected
    }

    /// 是否可以撤销申请。
    ///
    /// **后端没有提供撤销接口** —— 只有后台管理端的 `user/userCancelApply/add`。
    /// 所以客户端在审核中时只能引导联系客服,不能假装有这个能力。
    var canWithdraw: Bool { false }

    /// 标题文案
    var title: String {
        switch phase {
        case .none: return "未申请注销"
        case .pending: return "注销申请审核中"
        case .rejected: return "上次注销申请未通过"
        case .approved: return "注销申请已通过"
        }
    }

    /// 说明文案
    var detail: String {
        switch phase {
        case .none:
            return "注销后账号数据将无法恢复。提交申请后需要人工审核。"
        case .pending:
            return "我们正在审核你的申请,期间账号仍可正常使用。如需撤销请联系客服。"
        case .rejected:
            let opinion = auditOpinion?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return opinion.isEmpty ? "上次申请未通过,你可以重新提交。" : "未通过原因:\(opinion)"
        case .approved:
            return "账号将在冷静期结束后永久删除。冷静期内请勿再产生资产变动。"
        }
    }

    /// 在列表里展示的原因(用户当初选的理由)
    var reasonText: String? {
        let name = cancelName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let extra = reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if name.isEmpty && extra.isEmpty { return nil }
        if extra.isEmpty { return name }
        if name.isEmpty { return extra }
        return "\(name):\(extra)"
    }
}

/// 注销原因选项。
///
/// 对应后端表 `zb_cancel`(`id` / `cancel_name`),
/// 接口 `cancel/cancel/list`。
struct CancelReason {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "cancelId") ?? "" }
    var name: String { raw.string("cancelName", "name", "cancel_name") ?? "其他" }
}

// MARK: - 服务

/// 注销相关的三个接口。
enum AccountDeletionService {

    /// 注销原因列表
    static func fetchReasons() async throws -> [CancelReason] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Account.cancelReasons, method: .get),
            as: JSONArrayPayload.self
        )
        return payload.items.map(CancelReason.init)
    }

    /// 查询当前注销状态。
    /// 后端在「从未申请」时返回 `success()`(data 为空),所以这里返回可选。
    static func fetchStatus() async throws -> AccountDeletionStatus? {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(path: API.Account.cancelStatus, method: .get),
            as: JSONObject.self
        )
        guard let raw, !raw.isEmpty else { return nil }
        return AccountDeletionStatus(raw)
    }

    /// 提交注销申请。
    static func apply(cancelId: String, reason: String) async throws {
        guard !cancelId.isEmpty else {
            throw APIError.business(code: -1, message: "请选择注销原因")
        }

        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Account.cancelApply,
                parameters: Endpoint.params(("cancelId", cancelId), ("reason", reason))
            )
        )
        Log.authLog("已提交注销申请 reasonId=\(cancelId)")
    }
}
