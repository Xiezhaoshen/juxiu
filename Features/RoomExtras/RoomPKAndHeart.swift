import Foundation

extension API {

    enum RoomPK {
        static let invite = "direct/directPkRecord/inviteDirectPK"
        static let audit = "direct/directPkRecord/auditRoomPK"
        static let cancel = "direct/directPkRecord/cancelRoomPK"
        static let finish = "direct/directPkRecord/finalPenalty"
        static let current = "direct/directPkRecord/getDirectPkRecord"
        static let roomList = "direct/directPkRecord/pkDirectList"
        static let start = "direct/directPkRecord/startPK"
        static let causes = "direct/directPkCause/list"
    }
}

/// PK 候选房间(`zb_direct_seeding` 精简)。
struct PKRoomSummary: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var id: String { raw.string("id", "directId") ?? "" }
    var title: String { raw.string("title", "roomTitle") ?? "直播间" }
    var userId: String { raw.string("userId", "anchorUserId") ?? "" }
    var nickname: String { raw.string("nickname", "nickName", "userName") ?? "主播" }
    var avatar: String? { raw.string("userAvatar", "userImage", "avatar", "headImg") }
    var directType: Int { raw.int("directType", "roomType") ?? 0 }
}

/// PK 失败/提前结束原因(`zb_direct_pk_cause`)。
struct PKCause: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var id: String { raw.string("id") ?? "" }
    var name: String { raw.string("causeName", "name", "title") ?? "原因" }
}

enum RoomPKService {

    /// 当前 PK 信息。
    static func fetchCurrent(roomId: String) async throws -> JSONObject? {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.RoomPK.current,
                method: .post,
                parameters: Endpoint.params(("directId", roomId))
            ),
            as: JSONObject.self
        )
        guard let raw, !raw.isEmpty else { return nil }
        return raw
    }

    /// 可邀请 PK 的房间列表。
    static func fetchRooms(roomId: String,
                           directType: Int? = nil,
                           page: Int = 1,
                           pageSize: Int = 50,
                           searchData: String = "") async throws -> [PKRoomSummary] {
        var params: [String: String] = [
            "directId": roomId,
            "pageNum": "\(page)",
            "pageSize": "\(pageSize)"
        ]
        if let directType { params["directType"] = "\(directType)" }
        if !searchData.isEmpty { params["searchData"] = searchData }
        let result = try await APIClient.shared.request(
            Endpoint(path: API.RoomPK.roomList, method: .get, parameters: params),
            as: PageResult<JSONObject>.self
        )
        return result.items.map(PKRoomSummary.init)
    }

    /// 邀请房间 PK。
    static func invite(roomId: String, invitedRoomId: String, place: Int? = nil) async throws {
        var params: [String: String] = [
            "directId": roomId,
            "invitedDirectId": invitedRoomId
        ]
        if let place { params["place"] = "\(place)" }
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomPK.invite, method: .get, parameters: params)
        )
    }

    /// 同意 / 拒绝邀请。`status`:1 同意,2 拒绝。
    static func audit(roomId: String, invitedRoomId: String, status: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomPK.audit,
                method: .post,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("invitedDirectId", invitedRoomId),
                    ("status", status)
                )
            )
        )
    }

    /// 取消邀请。
    static func cancel(roomId: String, invitedRoomId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomPK.cancel,
                method: .post,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("invitedDirectId", invitedRoomId)
                )
            )
        )
    }

    /// 提前结束 PK。
    static func finish(pkId: String, endCause: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomPK.finish,
                method: .get,
                parameters: Endpoint.params(
                    ("pkId", pkId),
                    ("endCause", endCause)
                )
            )
        )
    }

    /// 开始 PK。单房间 PK 用 `pkType = 1`。
    static func start(roomId: String,
                      opponentRoomId: String,
                      selfUserId: String,
                      opponentUserId: String,
                      pkType: Int = 1,
                      isOwner: Bool = true,
                      countdownSeconds: Int = 300) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomPK.start,
                method: .post,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("redDirectIds", roomId),
                    ("blueDirectIds", opponentRoomId),
                    ("redUserIds", selfUserId),
                    ("blueUserIds", opponentUserId),
                    ("pkType", pkType),
                    ("isOwner", isOwner ? 1 : 0),
                    ("pkCountdownSeconds", countdownSeconds)
                )
            )
        )
    }

    /// 提前结束原因列表。
    static func fetchCauses() async throws -> [PKCause] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(path: API.RoomPK.causes, method: .get),
            as: [JSONObject].self
        ) ?? []
        return items.map(PKCause.init)
    }
}

/// 心动连线 / 星球房信息(`PlanetStatusBean`)。
struct RoomHeartInfo: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var stage: Int { raw.int("stage") ?? 0 }
    var residueTime: String? { raw.string("residueTime") }
    var result: String? { raw.string("result") }
    var heartRateValues: [String] {
        (raw.value("heartRateValue") as? [String]) ?? []
    }
}

enum RoomHeartService {

    /// 开始下一阶段 / 延迟。`opType` 为阶段(1 邂逅 / 2 心动 / 3 关系设置),`status` 1 开始 / 2 延迟。
    static func startConnect(roomId: String, opType: String, status: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomHeart.start,
                method: .post,
                parameters: Endpoint.params(
                    ("roomId", roomId),
                    ("opType", opType),
                    ("status", status)
                )
            )
        )
    }

    /// 查询直播间其他信息(阶段/倒计时/心动值)。
    static func fetchInfo(roomId: String) async throws -> RoomHeartInfo {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.RoomHeart.info,
                method: .post,
                parameters: Endpoint.params(("directId", roomId))
            ),
            as: JSONObject.self
        )
        return RoomHeartInfo(raw ?? JSONObject([:]))
    }

    /// 设置良缘关系。
    static func setRelation(roomId: String, goodFateId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomHeart.set,
                method: .post,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("goodFateId", goodFateId)
                )
            )
        )
    }

    /// 牵手失败。
    static func handFailed(roomId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomHeart.handFailed,
                method: .post,
                parameters: Endpoint.params(("roomId", roomId))
            )
        )
    }
}
