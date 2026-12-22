import Foundation

/// 麦位操作服务。
///
/// ⚠️ **路径与参数已按后端源码逐条核对**(`RestDirectSeedingController`)。
///
/// 这里曾经用 `live/directSeeding/*` 前缀 —— 那是从 Android `BaseRequestApi`
/// 里抄的,但那个常量对应的是**另一套部署**。本套后端 `/api/v1/live/*`
/// 一条都不存在,所以那些请求全会 404。
///
/// 教训:Android 的接口常量只能证明「某处曾这样调过」,
/// 不能证明「当前这套后端支持它」。参数名更是抄不到,必须读 Controller 签名。
enum SeatService {

    // MARK: - 麦位列表

    /// 麦位列表。`barleyList(directId)`
    static func fetchSeats(roomId: String) async throws -> [SeatModel] {
        let payload = try await APIClient.shared.request(
            Endpoint(
                path: API.Live.seatList,
                parameters: Endpoint.params(("directId", roomId))
            ),
            as: JSONArrayPayload.self
        )
        return payload.items.map(SeatModel.init)
    }

    // MARK: - 上麦申请

    /// 申请上麦。`userSeat(directId, barleyNum)`
    ///
    /// `barleyNum` 是目标麦位号;不传由服务端分配。
    static func applyUpWheat(roomId: String, seatIndex: Int?) async throws {
        var params: [String: String] = ["directId": roomId]
        if let seatIndex, seatIndex > 0 {
            params["barleyNum"] = String(seatIndex)
        }

        try await APIClient.shared.requestVoid(
            Endpoint(path: "direct/directSeeding/userSeat", parameters: params)
        )
        Log.liveLog("已申请上麦 room=\(roomId) seat=\(seatIndex.map(String.init) ?? "自动")")
    }

    /// 取消上麦申请。`cancelUserSeat(directId)`
    static func cancelApply(roomId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: "direct/directSeeding/cancelUserSeat",
                parameters: Endpoint.params(("directId", roomId))
            )
        )
    }

    /// 下麦。`initiativeSeat(directId, type, othUserId)`
    ///
    /// `type` 区分「自己下麦 / 被抱下麦」,按后端注释取 1。
    static func leaveSeat(roomId: String, type: Int = 1) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: "direct/directSeeding/initiativeSeat",
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("type", type)
                )
            )
        )
    }

    /// 审批上麦申请。`verseSeatAudit(mackId, auditStatus)`
    ///
    /// - Parameters:
    ///   - mackId: 麦位记录 ID(**不是 userId**)
    ///   - approved: true 同意 / false 拒绝
    static func auditSeat(mackId: String, approved: Bool) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: "direct/directSeeding/verseSeatAudit",
                parameters: Endpoint.params(
                    ("mackId", mackId),
                    ("auditStatus", approved ? 1 : 0)
                )
            )
        )
    }

    /// 上麦申请列表(房主视角)。`userWheatList(directId)`
    static func fetchApplyList(roomId: String) async throws -> [JSONObject] {
        let payload = try await APIClient.shared.request(
            Endpoint(
                path: "direct/directSeeding/userWheatList",
                parameters: Endpoint.params(("directId", roomId))
            ),
            as: JSONArrayPayload.self
        )
        return payload.items
    }

    // MARK: - 麦位管理

    /// 封麦 / 解封。`closedSeat(wheatId)` / `closedIsOpen(wheatId)`
    ///
    /// **参数是麦位记录 ID(`wheatId`),不是麦位序号。**
    static func setSeatLocked(wheatId: String, locked: Bool) async throws {
        let path = locked
            ? "direct/directSeeding/closedSeat"
            : "direct/directSeeding/closedIsOpen"

        try await APIClient.shared.requestVoid(
            Endpoint(path: path, parameters: Endpoint.params(("wheatId", wheatId)))
        )
    }

    /// 禁言 / 解除。`bannedDirect(directSeedingId, type, duration, outUserId)`
    ///
    /// - Parameters:
    ///   - type: 封禁类型(后端按 1 处理麦位禁言)
    ///   - duration: 时长(秒/天按后端约定,这里传天)
    static func setUserMuted(roomId: String,
                             targetUserId: String,
                             muted: Bool,
                             type: Int = 1,
                             duration: Int = 1) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: "direct/directSeeding/bannedDirect",
                parameters: Endpoint.params(
                    ("directSeedingId", roomId),
                    ("type", type),
                    ("duration", muted ? duration : 0),
                    ("outUserId", targetUserId)
                )
            )
        )
    }

    /// 换麦。`updateWheat(seatNum, directId)`
    static func switchSeat(roomId: String, toSeatNum: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: "direct/directSeeding/updateWheat",
                parameters: Endpoint.params(
                    ("seatNum", toSeatNum),
                    ("directId", roomId)
                )
            )
        )
    }

    /// 踢出房间。`kickOutRoom(directId, outUserId)`
    static func kickOut(roomId: String, userId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: "direct/directSeeding/kickOutRoom",
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("outUserId", userId)
                )
            )
        )
    }

    // MARK: - 房主 / 管理员麦位操作(对齐安卓 1.2.5)

    /// 主持人自己上麦。`houseSeat(directId, seatNum)`。
    static func hostSeat(roomId: String, seatNum: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: "direct/directSeeding/houseSeat",
                method: .post,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("seatNum", seatNum)
                )
            )
        )
    }

    /// 主持人邀请用户上麦。`naplesSeat(directId, othUserId, barleyNum)`。
    static func inviteToSeat(roomId: String, userId: String, barleyNum: Int? = nil) async throws {
        var params: [String: String] = [
            "directId": roomId,
            "othUserId": userId
        ]
        if let barleyNum { params["barleyNum"] = "\(barleyNum)" }
        try await APIClient.shared.requestVoid(
            Endpoint(path: "direct/directSeeding/naplesSeat",
                     method: .post,
                     parameters: params)
        )
    }

    /// 上麦申请审核。`userSeatAudit(mackId, auditStatus)`。
    /// 安卓 `ApplyWheatPop` / `InviteWheatPop` 用 1 同意、2 拒绝。
    static func auditSeatApplication(mackId: String, approved: Bool) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: "direct/directSeeding/userSeatAudit",
                method: .post,
                parameters: Endpoint.params(
                    ("mackId", mackId),
                    ("auditStatus", approved ? 1 : 2)
                )
            )
        )
    }

    /// 聊天室摄像头开关。`closedCamera(wheatId)`。
    static func toggleCamera(wheatId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: "direct/directSeeding/closedCamera",
                method: .post,
                parameters: Endpoint.params(("wheatId", wheatId))
            )
        )
    }

    /// 电台麦位价格。`getRadio(barleyNum, directSeedingId, wheatId)`。
    static func fetchRadioInfo(roomId: String,
                               barleyNum: Int,
                               wheatId: String) async throws -> RoomRadioInfo {
        // 线上 Controller 实际只声明了 `barleyNum`;Android 虽然多传
        // directSeedingId/wheatId,但后端签名里没有这两个参数,这里按真实签名传。
        let raw = try await APIClient.shared.request(
            Endpoint(
                path: "direct/directWheat/getRadio",
                method: .post,
                parameters: Endpoint.params(("barleyNum", barleyNum))
            ),
            as: JSONObject.self
        )
        return RoomRadioInfo(raw)
    }

    /// 购买电台麦位。`buyWheat(directSeedingId, wheatId)`。
    static func buyWheat(roomId: String, wheatId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: "direct/directWheat/buyWheat",
                method: .post,
                parameters: Endpoint.params(
                    ("directSeedingId", roomId),
                    ("wheatId", wheatId)
                )
            )
        )
    }
}

/// 电台麦位价格信息。
struct RoomRadioInfo: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var price: String { raw.string("wheatPrice", "price") ?? "0" }
    var duration: String { raw.string("wheatDuration", "duration") ?? "0" }
}

// MARK: - 上麦状态机

/// 观众在本房间的上麦状态。
///
/// 单独抽出来是因为这是个**容易重复请求**的地方:
/// 用户连点「申请上麦」会连发几次接口,后端不会去重,
/// 房主的申请列表里就会出现重复条目。
enum SeatApplyState: Equatable {
    /// 没在麦上,也没申请
    case idle
    /// 已发出申请,等待房主审批
    case applying
    /// 已在麦上
    case onSeat(index: Int)
    /// 申请被拒
    case rejected

    var canApply: Bool {
        switch self {
        case .idle, .rejected: return true
        case .applying, .onSeat: return false
        }
    }

    var buttonTitle: String {
        switch self {
        case .idle: return "申请上麦"
        case .applying: return "等待审批"
        case let .onSeat(index): return "下麦(\(index)号麦)"
        case .rejected: return "重新申请"
        }
    }
}
