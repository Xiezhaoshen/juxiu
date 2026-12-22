import Foundation

// MARK: - 房间背景

/// 语聊房背景。后端 `DirectBackdrop`。
struct RoomBackdrop {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var name: String { raw.string("backdropName", "name") ?? "房间背景" }
    var imageURL: String? { raw.string("backdropImg", "image", "url") }
    var sort: Int { raw.int("sort") ?? 0 }
}

// MARK: - 房间音乐

/// 音乐库歌曲与播放列表记录共用一套字段：
/// 后端 `Music` 和 `MusicPlay` 的字段几乎一致，区别只在 `isPlay` / `playStatus`。
struct RoomMusicTrack {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    /// 音乐库里的歌曲 id，也是 `addPlayMusic` 的 `musicIds`。
    var id: String { raw.string("id", "musicId") ?? "" }
    /// 播放列表记录 id，`startPlay` / `deletePlayMusic` 用的是它。
    var playlistId: String { raw.string("id") ?? "" }
    var musicId: String { raw.string("musicId", "id") ?? "" }
    var name: String { raw.string("musicName", "name") ?? "未命名歌曲" }
    var singer: String { raw.string("singer", "musicSinger") ?? "" }
    var coverURL: String? { raw.string("musicCover", "cover") }
    var musicURL: String? { raw.string("musicUrl", "url", "filePath") }
    var durationText: String { raw.string("musicNum", "duration", "musicTime") ?? "" }
    /// 音乐库接口返回：这首歌是否已经在房间播放列表里。
    var isInPlaylist: Bool { (raw.int("isPlay") ?? 0) == 1 }
    /// 播放列表接口返回：0 停止 / 1 播放中 / 2 暂停。
    var playStatus: Int { raw.int("playStatus") ?? 0 }
    var isPlaying: Bool { playStatus == 1 }
    var isPaused: Bool { playStatus == 2 }

    var statusText: String {
        switch playStatus {
        case 1: return "播放中"
        case 2: return "已暂停"
        default: return "未播放"
        }
    }

    var subtitle: String {
        if singer.isEmpty { return durationText }
        if durationText.isEmpty { return singer }
        return "\(singer) · \(durationText)"
    }

    /// 后端操作成功后本地立即更新播放状态，不必为了一个状态位整页重拉。
    func settingPlayStatus(_ status: Int) -> RoomMusicTrack {
        var dictionary = raw.raw
        dictionary["playStatus"] = status
        return RoomMusicTrack(JSONObject(dictionary))
    }

    /// 本地更新「是否已在播放列表」标记。
    func settingInPlaylist(_ value: Bool) -> RoomMusicTrack {
        var dictionary = raw.raw
        dictionary["isPlay"] = value ? 1 : 0
        return RoomMusicTrack(JSONObject(dictionary))
    }
}

// MARK: - KTV 点歌

/// 语聊房歌单里的歌曲。后端 `DirectOriginal`。
struct RoomKTVSong {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var name: String { raw.string("name", "originalName") ?? "未命名歌曲" }
    var price: Double { raw.double("price") ?? 0 }
    var directId: String { raw.string("directId") ?? "" }
    var createTime: String { raw.string("createTime") ?? "" }

    var priceText: String {
        price <= 0 ? "免费" : "\(String(format: "%.0f", price)) 钻"
    }
}

/// 已点歌曲 / 播放队列。后端 `DirectOriginalClickVO`。
struct RoomKTVOrder {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var originalId: String { raw.string("originalId") ?? "" }
    var originalName: String { raw.string("originalName", "name") ?? "未命名歌曲" }
    var originalPrice: Double { raw.double("originalPrice", "price") ?? 0 }
    /// 演唱者。
    var userId: String { raw.string("userId") ?? "" }
    var userName: String { raw.string("userName", "nickname") ?? "用户" }
    /// 点歌下单的人。
    var clickUserId: String { raw.string("clickUserId") ?? "" }
    var clickUserName: String { raw.string("clickUserName") ?? "用户" }
    var addIntegralNum: Double { raw.double("addIntegralNum") ?? 0 }
    var gapIntegralNum: Double { raw.double("gapIntegralNum") ?? 0 }
    /// 1 排队中 / 2 演唱中 / 3 已结束。
    var status: Int { raw.int("status") ?? 0 }
    var createTime: String { raw.string("createTime") ?? "" }

    var isQueued: Bool { status == 1 }
    var isSinging: Bool { status == 2 }
    var isFinished: Bool { status == 3 }

    var statusText: String {
        switch status {
        case 1: return "排队中"
        case 2: return "演唱中"
        case 3: return "已结束"
        default: return "已点"
        }
    }

    var priceText: String {
        let total = originalPrice + addIntegralNum
        if total <= 0 { return "免费" }
        return "\(String(format: "%.0f", total)) 钻"
    }

    var subtitle: String {
        var parts = ["演唱：\(userName)"]
        if !clickUserName.isEmpty { parts.append("点歌：\(clickUserName)") }
        parts.append(statusText)
        return parts.joined(separator: " · ")
    }
}

// MARK: - 用户节目单 / 歌单

/// 用户自己的节目单 / 歌单。后端 `UserOriginal`。
struct RoomProgramItem {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var name: String { raw.string("name") ?? "未命名" }
    /// 1 歌单 / 2 节目单。
    var type: Int { raw.int("type") ?? 1 }
    var createTime: String { raw.string("createTime") ?? "" }
}

enum RoomProgramKind: Int, CaseIterable {
    case songList = 1
    case programList = 2

    var title: String {
        switch self {
        case .songList: return "歌单"
        case .programList: return "节目单"
        }
    }
}

// MARK: - 竞拍 / 拍拍

/// 竞拍申请 / 当前竞拍。后端 `DirectPatApplyVo` / `DirectPatApplyDetail`。
struct RoomAuctionItem {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var userId: String { raw.string("userId") ?? "" }
    var userName: String { raw.string("userName", "nickname") ?? "用户" }
    var directId: String { raw.string("directId") ?? "" }
    var type: Int { raw.int("type") ?? 1 }
    var relationId: String { raw.string("relationId") ?? "" }
    var relationName: String { raw.string("relationName", "name") ?? "拍拍关系" }
    /// 关系生效天数（后端字段名是 dayNum，Android 传的是一口价时长选项的 minuteNum）。
    var dayNum: Int { raw.int("dayNum") ?? 0 }
    /// 竞拍时长（分钟）。
    var auctionDuration: Int { raw.int("auctionDuration") ?? 0 }
    var giftId: String { raw.string("giftId") ?? "" }
    var giftName: String { raw.string("giftName", "name") ?? "礼物" }
    var giftImage: String? { raw.string("giftImage", "image") }
    var giftNum: Int { raw.int("giftNum") ?? 1 }
    var integralNum: Double { raw.double("integralNum") ?? 0 }
    /// 0 申请中 / 1 进行中 / 2 已结束。
    var applyStatus: Int { raw.int("applyStatus", "status") ?? 0 }
    var startTime: String { raw.string("startTime") ?? "" }
    var createTime: String { raw.string("createTime") ?? "" }
    var winUserId: String { raw.string("winUserId") ?? "" }
    /// 剩余秒数（仅详情返回）。
    var remainSecondsNum: Int { raw.int("remainSecondsNum") ?? 0 }

    var isPending: Bool { applyStatus == 0 }
    var isRunning: Bool { applyStatus == 1 }
    var isFinished: Bool { applyStatus == 2 }

    var statusText: String {
        switch applyStatus {
        case 0: return "申请中"
        case 1: return "进行中"
        case 2: return "已结束"
        default: return "未知"
        }
    }

    var title: String {
        "\(userName) 的拍拍申请"
    }

    var giftText: String {
        "\(giftName) × \(giftNum)"
    }

    var detailText: String {
        var parts: [String] = []
        parts.append("关系：\(relationName)")
        if dayNum > 0 { parts.append("生效 \(dayNum) 分钟") }
        if auctionDuration > 0 { parts.append("竞拍 \(auctionDuration) 分钟") }
        parts.append(giftText)
        if integralNum > 0 { parts.append("一口价 \(String(format: "%.0f", integralNum)) 钻") }
        return parts.joined(separator: " · ")
    }

    var remainText: String {
        guard remainSecondsNum > 0 else { return "已结束" }
        let minutes = remainSecondsNum / 60
        let seconds = remainSecondsNum % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

/// 竞拍榜。后端 `PatUserVO`。
struct RoomAuctionRank {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var userId: String { raw.string("userId") ?? "" }
    var userName: String { raw.string("userName", "nickname") ?? "用户" }
    var userAvatar: String? { raw.string("userAvatar", "avatar") }
    /// 1 男 / 2 女。
    var userSex: Int { raw.int("userSex") ?? 0 }
    var integralNum: Double { raw.double("integralNum") ?? 0 }

    var amountText: String {
        "\(String(format: "%.0f", integralNum)) 钻"
    }
}

/// 竞拍时长选项。后端 `DirectPatDuration`。
struct RoomAuctionDuration {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var minuteNum: Int { raw.int("minuteNum") ?? 0 }
    var sort: Int { raw.int("sort") ?? 0 }

    var title: String { "\(minuteNum) 分钟" }
}

/// 竞拍礼物 / 通用礼物条目。后端 `GiftVo`(继承 `Goods`)。
struct RoomAuctionGift {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var name: String { raw.string("name") ?? "礼物" }
    var imageURL: String? { raw.string("image", "giftImage") }
    var price: Double { raw.double("price") ?? 0 }
    var giftNum: Int { raw.int("giftNum", "num") ?? 1 }
    var canSend: Bool { (raw.int("isSend") ?? 1) == 1 }

    var priceText: String {
        "\(String(format: "%.0f", price)) 钻"
    }
}

// MARK: - 牵手 / 良缘关系

/// 关系选项，用于竞拍发起时选择。
struct RoomRelationOption {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "relationId") ?? "" }
    var name: String { raw.string("name", "relationName") ?? "关系" }
    var type: Int { raw.int("type") ?? 2 }
}

/// 良缘关系记录。后端 `DirectHeartRateVO`。
struct RoomHeartRelation {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var roomId: String { raw.string("roomId", "directId") ?? "" }
    var userId: String { raw.string("userId") ?? "" }
    var toUserId: String { raw.string("toUserId") ?? "" }
    var userName: String { raw.string("nickname", "userName") ?? "用户" }
    var toUserName: String { raw.string("toNickname", "toUserName") ?? "用户" }
    var goodFateId: String { raw.string("goodFateId") ?? "" }
    var goodFateTitle: String { raw.string("goodFateTitle", "relationName") ?? "" }
    var heartRate: Int { raw.int("heartRate") ?? 0 }
    var giftValue: Int { raw.int("giftValue") ?? 0 }
    var dayNum: Int { raw.int("dayNum") ?? 0 }
    var isHand: Bool { (raw.int("isHand") ?? 0) == 1 }
    var handResult: Int { raw.int("handResult") ?? 0 }
    var expirationDate: String { raw.string("expirationDate") ?? "" }
    var createTime: String { raw.string("createTime") ?? "" }

    var title: String { "\(userName) ↔ \(toUserName)" }

    var subtitle: String {
        var parts: [String] = []
        if !goodFateTitle.isEmpty { parts.append(goodFateTitle) }
        if dayNum > 0 { parts.append("剩余 \(dayNum) 天") }
        if heartRate > 0 { parts.append("心动值 \(heartRate)") }
        if giftValue > 0 { parts.append("礼物值 \(giftValue)") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - 房型

/// 房间类型选项。后端 `DirectSeedingType`。
struct RoomTypeOption {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var title: String { raw.string("title", "name") ?? "房间类型" }
    var iconURL: String? { raw.string("icon") }
    /// 1 直播 / 2 音频 / 3 小窝 / 4 KTV。
    var roomType: Int { raw.int("roomType") ?? 0 }
    /// 0 直播间 / 1 语聊厅。
    var directType: Int { raw.int("directType") ?? 0 }
    var wheatNum: Int { raw.int("wheatNum") ?? 0 }

    var roomTypeText: String {
        switch roomType {
        case 1: return "直播"
        case 2: return "音频"
        case 3: return "小窝"
        case 4: return "KTV"
        default: return "类型 \(roomType)"
        }
    }
}

/// 房间标签。后端 `DirectTags`。
struct RoomTagOption {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var title: String { raw.string("tagsTitle", "title", "name") ?? "标签" }
    var iconURL: String? { raw.string("tagIcon", "icon") }
}

// MARK: - 游戏

/// 语聊开黑游戏（只读）。后端 `DirectGame`。
struct RoomGameItem {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var name: String { raw.string("name") ?? "游戏" }
    var iconURL: String? { raw.string("icon", "image") }
    var sort: Int { raw.int("sort") ?? 0 }
}
