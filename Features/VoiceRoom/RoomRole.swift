import Foundation

/// 房间角色。
///
/// 映射依据 Android `BlindCardiacAdapter` 的实测分支:
/// ```java
/// int userIdentity = roomSeatBean.getUserIdentity();
/// if (userIdentity == 0)      tvUserTag.setText("房主");
/// else if (userIdentity == 1) tvUserTag.setText("管理");
/// else                        tvUserTag.setVisibility(GONE);
/// ```
///
/// 另外 `ChatRoomActivity.switchRoomBySwipe` 里有一条隐含规则:
/// `userIdentity == 0`(房主)不参与上下滑切房 —— 自己正在播,滑走会尴尬。
enum RoomRole: Int, Equatable {
    case host = 0
    case admin = 1
    case audience = 2

    init(userIdentity: Int?) {
        switch userIdentity {
        case .some(0): self = .host
        case .some(1): self = .admin
        default: self = .audience
        }
    }

    var title: String? {
        switch self {
        case .host: return "房主"
        case .admin: return "管理"
        case .audience: return nil
        }
    }

    /// 麦位上是否显示身份角标
    var showsBadge: Bool { self != .audience }
}

/// 房间权限矩阵。
///
/// 单独抽成值类型是因为「谁能做什么」在 Android 端散落在十几个地方:
/// `Room9View` 判一次、`ManagerRoomActivity` 判一次、`Wheat9Adapter` 再判一次,
/// 三处口径不一致的情况几乎必然出现。这里收敛成一张表,并有测试固定。
struct RoomPermissions: Equatable {

    let role: RoomRole
    /// 当前用户是否就是房间所有者(影响切房行为)
    let isRoomOwner: Bool

    init(role: RoomRole, isRoomOwner: Bool? = nil) {
        self.role = role
        self.isRoomOwner = isRoomOwner ?? (role == .host)
    }

    // MARK: - 管理他人

    /// 能否审批上麦申请
    var canAuditApply: Bool { role == .host || role == .admin }

    /// 能否锁麦(封麦)
    var canLockSeat: Bool { role == .host }

    /// 能否禁言他人
    var canMuteOthers: Bool { role == .host || role == .admin }

    /// 能否踢人
    var canKick: Bool { role == .host || role == .admin }

    /// 能否管理管理员
    var canManageAdmins: Bool { role == .host }

    /// 能否解散房间
    var canDissolveRoom: Bool { role == .host }

    // MARK: - 自身行为

    /// 能否申请上麦。房主本来就在麦上,管理也可以申请。
    var canApplySeat: Bool { role != .host }

    /// 能否上下滑切房。房主不参与(对应 `switchRoomBySwipe` 的那条判断)。
    var canSwipeSwitchRoom: Bool { !isRoomOwner }

    /// 能否在公屏发言(被禁言时另行判断)
    var canSpeak: Bool { true }

    /// 长按麦位时应该显示哪些操作。
    /// 返回空数组表示不弹管理面板,直接看资料。
    var seatActions: [SeatAction] {
        var actions: [SeatAction] = []

        if canLockSeat { actions.append(.toggleLock) }
        if canMuteOthers { actions.append(.toggleMute) }
        if canKick { actions.append(.kick) }
        if canManageAdmins { actions.append(.toggleAdmin) }

        actions.append(.viewProfile)
        return actions
    }
}

/// 麦位管理操作
enum SeatAction: Equatable {
    case toggleLock
    case toggleMute
    case kick
    case toggleAdmin
    case viewProfile

    var title: String {
        switch self {
        case .toggleLock: return "封麦 / 解封"
        case .toggleMute: return "禁言 / 解除"
        case .kick: return "踢下麦"
        case .toggleAdmin: return "设为管理 / 取消"
        case .viewProfile: return "查看资料"
        }
    }

    var isDestructive: Bool {
        switch self {
        case .kick, .toggleLock: return true
        default: return false
        }
    }
}

// MARK: - 上麦申请

/// 一条上麦申请。
///
/// 对应接口 `direct/directSeeding/userWheatList`(Android `URL_ROOM_APPLY_SEAT_LIST`)。
struct SeatApplicant {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    /// 申请记录 ID。
    ///
    /// 后端审批接口是 `verseSeatAudit(mackId, auditStatus)` —— 这里要传的是
    /// **申请记录的 id**,不是 userId。传成 userId 会审批到错误的人。
    var id: String { raw.string("id", "applyId", "mackId", "wheatId") ?? "" }
    var userId: String { raw.string("userId", "user_id") ?? "" }
    var nickname: String { raw.string("nickname", "nickName") ?? "用户" }
    var avatar: String? { raw.string("userAvatar", "userImage", "avatar", "headImg") }
    /// 申请的目标麦位,空表示由服务端分配
    var seatIndex: Int? { raw.int("barleyNum", "seatIndex") }
    /// 申请时间(展示用)
    var appliedAt: String? { raw.string("createTime", "applyTime") }
    /// 申请附带的话术(有些房型允许留言)
    var message: String? { raw.string("content", "remark", "message") }

    var seatText: String {
        guard let seatIndex else { return "自动分配" }
        return "\(seatIndex) 号麦"
    }
}
