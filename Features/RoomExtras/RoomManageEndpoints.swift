import Foundation

extension API {

    /// 房间管理 / 设置相关接口。逐条对照线上 Swagger 与安卓 `BaseRequestApi`。
    enum RoomManage {
        /// 语聊房设置 → `directId` + title/announcement/directPassword/image/introduction/showGiftNum/automatic
        static let settings = "direct/directSeeding/chatRoomSettings"
        /// 房间管理员列表 → `directId`
        static let emceeList = "direct/directSeeding/emceeList"
        /// 添加/取消管理员 → `directId` + `othUserId` + `isEmcee`
        static let addEmcee = "direct/directSeeding/addEmcee"
        /// 全部管理员下麦 → `directId`
        static let emceeDown = "direct/directSeeding/emceeDown"
        /// 禁言用户列表 → `directSeedingId` + `nickName` + 分页
        static let bannedList = "direct/directSeeding/bannedDirectList"
        /// 禁言时长选项(分页列表)
        static let bannedDurations = "direct/directBannedDuration/list"
        /// 房间流水总览 → `directSeedingId`
        static let water = "direct/directSeeding/roomWater"
        /// 房间流水列表 → `directSeedingId` + `type` + 分页
        static let waterList = "direct/directSeeding/roomWaterList"
        /// 清除用户礼物值 → `directSeedingId` + `toUserId`
        static let clearUserGiftNum = "direct/directSeeding/clearUserGiftNum"
        /// 记录公屏聊天 → `directId` + `msg`
        static let recordChat = "direct/directSeeding/recordRoomChat"
        /// 发送弹幕 → `directSeedingId` + `data`
        static let sendTrumpet = "direct/directSeeding/sendTrumpetMsg"
        /// 房间类型列表 → `type`(0 直播间 / 1 语聊厅)
        static let roomTypes = "direct/directSeedingType/list"
        /// 生成房间号
        static let directShowId = "direct/directSeeding/getDirectShowId"
        /// 上一个创建的房间
        static let lastDirect = "direct/directSeeding/getLastDirect"
        /// 我的房间详情 → `directSeedingId`
        static let recordDetails = "direct/directSeeding/directRecordDetails"
    }
}

/// 房间管理员。
struct RoomEmcee: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var userId: String { raw.string("id", "userId") ?? "" }
    var nickname: String { raw.string("nickname", "nickName", "userName") ?? "用户" }
    var avatar: String? { raw.string("userAvatar", "userImage", "avatar", "headImg") }
    var showId: String? { raw.string("showId") }
}

/// 被禁言用户。
struct RoomBannedUser: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var userId: String { raw.string("id", "userId", "outUserId") ?? "" }
    var nickname: String { raw.string("nickname", "nickName", "userName") ?? "用户" }
    var avatar: String? { raw.string("userAvatar", "userImage", "avatar", "headImg") }
    var showId: String? { raw.string("showId") }
    var bannedTime: String? { raw.string("createTime", "bannedTime") }
}

/// 禁言时长选项(`BannedDurationTimeBean`)。
struct RoomBannedDuration: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var id: String { raw.string("id") ?? "" }
    var minuteNum: Int { raw.int("minuteNum", "minute") ?? 0 }
    var title: String { minuteNum > 0 ? "\(minuteNum) 分钟" : "未知时长" }
}

/// 房间流水总览(`RoomFlowData`)。
struct RoomWaterOverview: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var today: String { raw.string("dayDiamondNum") ?? "0" }
    var yesterday: String { raw.string("yesterDiamondNum") ?? "0" }
    var thisWeek: String { raw.string("weekDiamondNum") ?? "0" }
    var lastWeek: String { raw.string("lastWeekDiamondNum") ?? "0" }
    var thisMonth: String { raw.string("monthDiamondNum") ?? "0" }
    var lastMonth: String { raw.string("lastMonthDiamondNum") ?? "0" }
}

/// 房间流水明细(`RoomWaterListBean`)。
struct RoomWaterRecord: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var userId: String { raw.string("userId") ?? "" }
    var nickname: String { raw.string("nickname", "nickName") ?? "用户" }
    var showId: String? { raw.string("showId") }
    var diamondNum: String { raw.string("diamondNum") ?? "0" }
}

enum RoomWaterType: Int, CaseIterable {
    case today = 1
    case yesterday = 2
    case thisWeek = 3
    case lastWeek = 4
    case thisMonth = 5
    case lastMonth = 6

    var title: String {
        switch self {
        case .today: return "今日"
        case .yesterday: return "昨日"
        case .thisWeek: return "本周"
        case .lastWeek: return "上周"
        case .thisMonth: return "本月"
        case .lastMonth: return "上月"
        }
    }
}

enum RoomManageService {

    static func updateSettings(roomId: String, params: [String: String]) async throws {
        var body = params
        body["directId"] = roomId
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomManage.settings,
                     method: .post,
                     parameters: body)
        )
    }

    static func fetchEmcees(roomId: String) async throws -> [RoomEmcee] {
        let page = try await APIClient.shared.request(
            Endpoint(
                path: API.RoomManage.emceeList,
                method: .post,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("pageNum", 1),
                    ("pageSize", 100),
                    ("keywords", "")
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return page.items.map(RoomEmcee.init)
    }

    static func setEmcee(roomId: String, userId: String, isEmcee: Bool) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomManage.addEmcee,
                method: .post,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("othUserId", userId),
                    ("isEmcee", isEmcee ? 1 : 0)
                )
            )
        )
    }

    static func emceeDown(roomId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomManage.emceeDown,
                method: .post,
                parameters: Endpoint.params(("directId", roomId))
            )
        )
    }

    static func fetchBannedUsers(roomId: String,
                                 page: Int = 1,
                                 pageSize: Int = 50,
                                 nickname: String = "") async throws -> [RoomBannedUser] {
        var params: [String: String] = [
            "directSeedingId": roomId,
            "pageNum": "\(page)",
            "pageSize": "\(pageSize)"
        ]
        if !nickname.isEmpty { params["nickName"] = nickname }
        let result = try await APIClient.shared.request(
            Endpoint(path: API.RoomManage.bannedList, method: .post, parameters: params),
            as: PageResult<JSONObject>.self
        )

        return result.items.map(RoomBannedUser.init)
    }

    static func fetchBannedDurations() async throws -> [RoomBannedDuration] {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.RoomManage.bannedDurations, method: .get),
            as: PageResult<JSONObject>.self
        )
        return result.items.map(RoomBannedDuration.init)
    }

    static func fetchWater(roomId: String) async throws -> RoomWaterOverview {
        let raw = try await APIClient.shared.request(
            Endpoint(
                path: API.RoomManage.water,
                method: .post,
                parameters: Endpoint.params(("directSeedingId", roomId))
            ),
            as: JSONObject.self
        )
        return RoomWaterOverview(raw)
    }

    static func fetchWaterList(roomId: String,
                               type: RoomWaterType,
                               page: Int = 1,
                               pageSize: Int = 50) async throws -> [RoomWaterRecord] {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.RoomManage.waterList,
                method: .post,
                parameters: Endpoint.params(
                    ("directSeedingId", roomId),
                    ("type", type.rawValue),
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return result.items.map(RoomWaterRecord.init)
    }

    static func clearUserGiftNum(roomId: String, userId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomManage.clearUserGiftNum,
                method: .post,
                parameters: Endpoint.params(
                    ("directSeedingId", roomId),
                    ("toUserId", userId)
                )
            )
        )
    }

    static func recordChat(roomId: String, message: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomManage.recordChat,
                method: .post,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("msg", message)
                )
            )
        )
    }

    static func sendTrumpet(roomId: String, data: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomManage.sendTrumpet,
                method: .post,
                parameters: Endpoint.params(
                    ("directSeedingId", roomId),
                    ("data", data)
                )
            )
        )
    }

    static func fetchViewers(roomId: String) async throws -> [RoomViewer] {
        let payload = try await APIClient.shared.request(
            Endpoint(
                path: API.Live.viewers,
                parameters: Endpoint.params(
                    ("directSeedingId", roomId),
                    ("pageNum", 1),
                    ("pageSize", 100)
                )
            ),
            as: JSONArrayPayload.self
        )
        return payload.items.map(RoomViewer.init)
    }
}
