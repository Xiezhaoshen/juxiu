import Foundation

/// 房间扩展能力接口常量。
///
/// 每一条都按本套后端 `zhongben-app` Controller 的真实方法(`GET` / `POST`)
/// 与参数名核对过；Android `BaseRequestApi` 的常量名写在注释里，便于双向对照。
///
/// 注意：`URL_ROOM_BACKGROUND_PAGE` 在 Android 指向
/// `direct/directBackdrop/list`(GET)，本文件按本任务指定的
/// `direct/directSeeding/backdropList` 实现；后者在
/// `RestDirectSeedingController` 里是 **POST**，不是 GET。
extension API {

    enum RoomBackdrop {
        /// 语聊房背景列表(POST，`pageNum / pageSize`)。
        static let list = "direct/directSeeding/backdropList"
        /// 备用列表接口(Android `URL_ROOM_BACKGROUND_PAGE`，GET)。
        /// 本套后端里 `RestDirectBackdropController` 也提供它；当主接口
        /// 返回 404/405（例如部署版本把 `backdropList` 改成了 GET）时回退到这里。
        static let fallbackList = "direct/directBackdrop/list"
        /// 设置背景(POST，`directSeedingId / directBackdropId`)。
        static let set = "direct/directSeeding/setBackdrop"
    }

    enum RoomMusic {
        /// 我的音乐库(GET，`pageNum / pageSize / musicName / directId`)，
        /// 返回 `isPlay` 标记当前歌曲是否已在房间播放列表。
        static let library = "music/music/musicList"
        /// 直播间播放列表(GET，`pageNum / pageSize / directId`)。
        static let playlist = "music/music/playMusicList"
        /// 直播间当前播放详情(GET，`directId`)。
        static let current = "music/music/playMusicDetail"
        /// 把音乐库歌曲加入播放列表(POST，`musicIds / directId`)。
        static let addToPlaylist = "music/music/addPlayMusic"
        /// 从播放列表移除(POST，`musicIds`) —— 传播放列表记录 id。
        static let removeFromPlaylist = "music/music/deletePlayMusic"
        /// 切到某一首(POST，`musicId`) —— 传播放列表记录 id。
        static let start = "music/music/startPlay"
        /// 停止 / 暂停(POST，`directId / playStatus`，0 停止，2 暂停)。
        static let stop = "music/music/stopPlay"
        /// 上传本地音乐到我的音乐库(POST，`musicName / musicUrl / singer / musicNum / musicCover / sort`)。
        static let addMusic = "music/music/addMusic"
        /// 删除音乐库歌曲(POST，`musicIds`)。
        static let deleteMusic = "music/music/deleteMusic"
    }

    enum RoomKTV {
        /// 语聊房歌单列表(GET，`pageNum / pageSize / directId`)。
        static let songs = "direct/directOriginal/originalList"
        /// 新增歌曲(POST，`name / price / directId`)。
        static let addSong = "direct/directOriginal/addOriginal"
        /// 编辑歌曲(POST，`id / name / price / directId`)。
        static let editSong = "direct/directOriginal/editOriginal"
        /// 删除歌曲(POST，`id`)。
        static let deleteSong = "direct/directOriginal/deleteOriginal"
        /// 已点歌单 / 播放队列(GET，`pageNum / pageSize / directId`)。
        static let orders = "direct/directOriginal/originalPlayList"
        /// 点歌下单(POST，`originalId / directId / toUserId`)，会扣钻。
        static let order = "direct/directOriginal/clickOriginal"
        /// 开始演唱(POST，`originalClickId`)。
        static let startSing = "direct/directOriginal/startSing"
        /// 结束演唱(POST，`originalClickId`)。
        static let stopSing = "direct/directOriginal/stopSing"
        /// 给排队歌曲加价(POST，`originalClickId / directId / addDiamondNum`)。
        static let raisePrice = "direct/directOriginal/raisePrice"
    }

    /// 用户自己的节目单 / 歌单，对应 RoomMorePop 的「节目单」「歌单」。
    enum RoomProgram {
        /// 列表(GET，`pageNum / pageSize / type / toUserId`)，
        /// type: 1 歌单 / 2 节目单。
        static let list = "user/userOriginal/originalList"
        /// 新增(POST，`name / type`)。
        static let add = "user/userOriginal/addOriginal"
        /// 编辑(POST，`originalId / name`)。
        static let edit = "user/userOriginal/editOriginal"
        /// 删除(POST，`id`)。
        static let delete = "user/userOriginal/deleteOriginal"
    }

    /// 语聊房竞拍(后端命名是 `pat` / 拍拍)。
    enum RoomAuction {
        /// 竞拍申请列表(GET，`directId / pageNum / pageSize`)。
        static let list = "direct/directPatApply/patList"
        /// 当前进行中的竞拍详情(POST，`directId`，无进行中时 data 为空)。
        static let detail = "direct/directPatApply/patDetail"
        /// 竞拍排行榜(POST，`patApplyId / pageNum / pageSize`)。
        static let ranks = "direct/directPatApply/patUserList"
        /// 开始竞拍(POST，`patApplyId`)。
        static let start = "direct/directPatApply/startPat"
        /// 提前结束竞拍(POST，`directId`)。
        static let stop = "direct/directPatApply/stopPat"
        /// 删除竞拍申请(POST，`patApplyId`)。
        static let delete = "direct/directPatApply/deletePat"
        /// 发起竞拍(POST，`directId / type / relationId / dayNum /
        /// auctionDuration / giftId / giftNum`)。
        static let initiate = "direct/directPatApply/initiatePat"
        /// 竞拍时长选项(GET，无参数)。
        static let durations = "direct/directPatDuration/list"
    }

    /// 牵手 / 良缘关系，对应 Android `PlanetRelationListActivity`。
    /// 注意：后端没有 planet / guardian 命名的接口，该页面实际调用的是
    /// `directHeartRate/getPage`。
    enum RoomHeart {
        /// 良缘关系列表(POST，`pageNum / pageSize / keyword / directId / otherUserId`)。
        static let list = "direct/directHeartRate/getPage"
        /// 开始下一阶段 / 延迟(`roomId` / `opType` / `status`)。
        static let start = "direct/directHeartRate/startHeartConnect"
        /// 查询直播间其他信息(`directId`)。
        static let info = "direct/directHeartRate/queryDirectOtherInfo"
        /// 设置良缘关系(`directId` / `goodFateId`)。
        static let set = "direct/directHeartRate/setHeartRate"
        /// 牵手失败(`roomId`)。
        static let handFailed = "direct/directHeartRate/handFailed"
        /// 删除良缘关系(`goodFateId`)。线上新增,安卓旧包未接。
        static let delete = "direct/directHeartRate/deleteHeartRate"
    }

    enum RoomRelation {
        /// 我的关系列表(GET，`type`；拍拍关系用 type = 2)。
        static let list = "user/userRelation/relationList"
        /// 新增自定义关系(GET，`type / name`)。
        static let save = "user/userRelation/saveRelation"
    }

    /// 更换房型 / 转房型。Android `ChangeRoomActivity` 用的是这里整套
    /// `direct/directSeedingType/*`，而不是 `live/directSeeding/updateType`。
    enum RoomType {
        /// 营业厅房间类型(GET，无参数)。
        static let businessList = "direct/directSeedingType/businessTypelist"
        /// 更换房型(GET，`directId / typeId / tagId`)。
        static let update = "direct/directSeedingType/updateSeedingType"
        /// 转双人房(GET，`directId`)。
        static let toDuet = "direct/directSeedingType/toDuet"
        /// 转 KTV 房(GET，`directId`)。
        static let toKtv = "direct/directSeedingType/toKtv"
        /// 转拍卖房(GET，`directId`)。
        static let toPat = "direct/directSeedingType/toPat"
        /// 转回普通房(GET，`directId`)。
        static let toRegular = "direct/directSeedingType/toRegular"
        /// 转结婚房(GET，`directId / toUserIds`)。
        static let toMarry = "direct/directSeedingType/toMarry"
    }

    /// 语聊开黑游戏(只读列表)。Android RoomMorePop 的「游戏」入口用的是
    /// `trigonal/trigonalGame/list`(大转盘 / 海洋探险，属概率玩法)，
    /// 本项目按合规要求不接入；这里用后端真实存在的开黑游戏表。
    enum RoomGame {
        /// 开黑游戏列表(GET，`name` 可选)。
        static let list = "direct/directGame/list"
    }

    enum RoomScreen {
        /// 一键清屏(POST，`directSeedingId`)。
        static let clear = "direct/directSeeding/clearAllIngate"
        /// 一键清除全麦礼物值(POST，`directSeedingId`)；Android 的「清除魅力值」
        /// 实际调用的就是它。
        static let clearGiftNum = "direct/directSeeding/clearAllGiftNum"
    }
}
