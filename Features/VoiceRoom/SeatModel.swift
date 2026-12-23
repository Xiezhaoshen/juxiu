import Foundation

/// 麦位。
///
/// 对应 Android `RoomSeatBean`(字段:`barleyNum` / `userId` / `isCamera` / `isMic` /
/// `giftNum` / `charmValue` / `wheatId`)以及后端表 `zb_direct_wheat`。
struct SeatModel {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    /// 麦位序号。0 是主持人(房主)
    var index: Int { raw.int("barleyNum", "barley_no", "seatIndex", "index") ?? 0 }
    /// 麦位记录 ID。封麦 / 解封接口用的是它(`wheatId`),而不是麦位序号。
    var wheatId: String {
        raw.string("id", "wheatId", "wheat_id") ?? ""
    }
    /// 麦上用户 ID,空表示空麦
    var userId: String? {
        let value = raw.string("userId", "user_id")
        return (value?.isEmpty ?? true) ? nil : value
    }
    var nickname: String { raw.string("nickname", "nickName", "userName") ?? "" }
    var avatar: String? { raw.string("userAvatar", "userImage", "avatar", "headImg") }
    /// 是否开摄像头
    var isCameraOn: Bool { raw.bool("isCamera", "camera") ?? false }
    /// 是否开麦
    var isMicOn: Bool { raw.bool("isMic", "mic") ?? true }
    /// 是否被房主锁定(不允许上麦)
    var isLocked: Bool { raw.bool("isLock", "lock") ?? false }
    /// 是否被静音(管理员操作)
    var isMuted: Bool { raw.bool("isMute", "mute") ?? false }
    /// 本麦位收到的礼物值
    var giftValue: Double { raw.double("giftNum", "giftValue") ?? 0 }
    /// 魅力值(驱动麦位光圈/皇冠)
    var charmValue: Double { raw.double("charmValue", "charm") ?? 0 }
    /// 麦位光圈音量(0~100),由 TRTC `onUserVoiceVolume` 驱动
    var volume: Int = 0

    var isEmpty: Bool { userId == nil }

    /// 是不是主持人位
    var isHost: Bool { index == 0 }
    /// 角色(房主 / 管理 / 观众)。后端 `zb_direct_wheat.userIdentity`。
    var role: RoomRole { RoomRole(userIdentity: raw.int("userIdentity", "identity")) }
}

/// 麦位集合。
///
/// 做了两件 Android 没做的事:
/// 1. **补齐空麦**:后端只返回有人的麦位,视图需要固定 `seatCount` 个格子,
///    这里按 index 补空,避免视图层到处判空。
/// 2. **音量更新走独立方法**:TRTC 的 `onUserVoiceVolume` 每秒回调一次,
///    如果每次都重建整个数组,列表会闪。
struct SeatCollection {

    private(set) var seats: [SeatModel]

    init(seats: [SeatModel], seatCount: Int) {
        self.seats = Self.normalize(seats, seatCount: seatCount)
    }

    /// 按 `seatCount` 补齐 / 截断,并按 index 排序。
    private static func normalize(_ seats: [SeatModel], seatCount: Int) -> [SeatModel] {
        guard seatCount > 0 else { return [] }

        var byIndex: [Int: SeatModel] = [:]
        for seat in seats where seat.index >= 0 && seat.index < seatCount {
            byIndex[seat.index] = seat
        }

        return (0..<seatCount).map { index in
            byIndex[index] ?? SeatModel(JSONObject([
                "barleyNum": index,
                "userId": ""
            ]))
        }
    }

    mutating func updateVolume(userId: String, volume: Int) {
        guard let index = seats.firstIndex(where: { $0.userId == userId }) else { return }
        seats[index].volume = volume
    }

    func seat(for userId: String) -> SeatModel? {
        seats.first { $0.userId == userId }
    }

    var occupiedCount: Int {
        seats.filter { !$0.isEmpty }.count
    }
}
