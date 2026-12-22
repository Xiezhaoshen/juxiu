import XCTest
@testable import JuxiuLive

final class RoomExtrasTests: XCTestCase {

    func testBackdropParsing() {
        let backdrop = RoomBackdrop(JSONObject([
            "id": "bg1",
            "backdropName": "星空",
            "backdropImg": "https://example.com/bg.png",
            "sort": 3
        ]))
        XCTAssertEqual(backdrop.id, "bg1")
        XCTAssertEqual(backdrop.name, "星空")
        XCTAssertEqual(backdrop.imageURL, "https://example.com/bg.png")
        XCTAssertEqual(backdrop.sort, 3)
    }

    func testMusicLibraryAndPlaylistParsing() {
        let libraryTrack = RoomMusicTrack(JSONObject([
            "id": "m1",
            "musicName": "夜曲",
            "singer": "周杰伦",
            "musicUrl": "https://example.com/m1.mp3",
            "musicNum": "03:45",
            "isPlay": 1
        ]))
        XCTAssertEqual(libraryTrack.id, "m1")
        XCTAssertEqual(libraryTrack.name, "夜曲")
        XCTAssertEqual(libraryTrack.singer, "周杰伦")
        XCTAssertEqual(libraryTrack.durationText, "03:45")
        XCTAssertTrue(libraryTrack.isInPlaylist)
        XCTAssertFalse(libraryTrack.isPlaying)

        let playlistTrack = RoomMusicTrack(JSONObject([
            "id": "play1",
            "musicId": "m1",
            "musicName": "夜曲",
            "playStatus": 2
        ]))
        XCTAssertEqual(playlistTrack.id, "play1")
        XCTAssertEqual(playlistTrack.musicId, "m1")
        XCTAssertTrue(playlistTrack.isPaused)
        XCTAssertEqual(playlistTrack.statusText, "已暂停")

        let playing = playlistTrack.settingPlayStatus(1)
        XCTAssertTrue(playing.isPlaying)
        XCTAssertEqual(playing.statusText, "播放中")
    }

    func testKTVSongAndOrderParsing() {
        let song = RoomKTVSong(JSONObject([
            "id": "s1",
            "name": "晴天",
            "price": 50,
            "directId": "r1"
        ]))
        XCTAssertEqual(song.name, "晴天")
        XCTAssertEqual(song.priceText, "50 钻")

        let order = RoomKTVOrder(JSONObject([
            "id": "o1",
            "originalName": "晴天",
            "originalPrice": 50,
            "addIntegralNum": 20,
            "userId": "u2",
            "userName": "小麦",
            "clickUserId": "u3",
            "clickUserName": "点歌人",
            "status": 1
        ]))
        XCTAssertEqual(order.statusText, "排队中")
        XCTAssertTrue(order.isQueued)
        XCTAssertEqual(order.priceText, "70 钻")
        XCTAssertTrue(order.subtitle.contains("演唱：小麦"))
        XCTAssertTrue(order.subtitle.contains("点歌：点歌人"))

        let singing = RoomKTVOrder(JSONObject(["id": "o2", "status": 2]))
        XCTAssertTrue(singing.isSinging)
        XCTAssertEqual(singing.statusText, "演唱中")
    }

    func testAuctionParsing() {
        let item = RoomAuctionItem(JSONObject([
            "id": "a1",
            "userId": "u1",
            "userName": "主播A",
            "relationName": "专属守护",
            "dayNum": 30,
            "auctionDuration": 5,
            "giftName": "玫瑰",
            "giftNum": 2,
            "integralNum": 100,
            "applyStatus": 1,
            "remainSecondsNum": 65
        ]))
        XCTAssertEqual(item.title, "主播A 的拍拍申请")
        XCTAssertEqual(item.statusText, "进行中")
        XCTAssertTrue(item.isRunning)
        XCTAssertEqual(item.giftText, "玫瑰 × 2")
        XCTAssertEqual(item.remainText, "1:05")
        XCTAssertTrue(item.detailText.contains("关系：专属守护"))
        XCTAssertTrue(item.detailText.contains("竞拍 5 分钟"))

        let rank = RoomAuctionRank(JSONObject([
            "userId": "u9",
            "userName": "土豪",
            "integralNum": 888
        ]))
        XCTAssertEqual(rank.amountText, "888 钻")

        let duration = RoomAuctionDuration(JSONObject(["id": "d1", "minuteNum": 30]))
        XCTAssertEqual(duration.title, "30 分钟")

        let gift = RoomAuctionGift(JSONObject([
            "id": "g1",
            "name": "玫瑰",
            "price": 10,
            "isSend": 0
        ]))
        XCTAssertFalse(gift.canSend)
        XCTAssertEqual(gift.priceText, "10 钻")
    }

    func testHeartRelationParsing() {
        let relation = RoomHeartRelation(JSONObject([
            "id": "h1",
            "nickname": "甲",
            "toNickname": "乙",
            "goodFateTitle": "良缘",
            "dayNum": 7,
            "heartRate": 99,
            "giftValue": 12,
            "expirationDate": "2027-01-01 00:00:00"
        ]))
        XCTAssertEqual(relation.title, "甲 ↔ 乙")
        XCTAssertTrue(relation.subtitle.contains("良缘"))
        XCTAssertTrue(relation.subtitle.contains("剩余 7 天"))
        XCTAssertEqual(relation.expirationDate, "2027-01-01 00:00:00")
    }

    func testRoomTypeAndGameParsing() {
        let type = RoomTypeOption(JSONObject([
            "id": "t1",
            "title": "KTV",
            "roomType": 4,
            "directType": 1,
            "wheatNum": 8
        ]))
        XCTAssertEqual(type.title, "KTV")
        XCTAssertEqual(type.roomTypeText, "KTV")
        XCTAssertEqual(type.wheatNum, 8)

        let tag = RoomTagOption(JSONObject(["id": "tag1", "tagsTitle": "治愈"]))
        XCTAssertEqual(tag.title, "治愈")

        let game = RoomGameItem(JSONObject([
            "id": "game1",
            "name": "谁是卧底",
            "icon": "https://example.com/g.png"
        ]))
        XCTAssertEqual(game.name, "谁是卧底")
    }

    func testProgramParsingAndKindTitles() {
        XCTAssertEqual(RoomProgramKind.songList.rawValue, 1)
        XCTAssertEqual(RoomProgramKind.programList.title, "节目单")

        let item = RoomProgramItem(JSONObject([
            "id": "p1",
            "name": "我的歌单",
            "type": 1,
            "createTime": "2026-12-22 10:00:00"
        ]))
        XCTAssertEqual(item.name, "我的歌单")
        XCTAssertEqual(item.type, 1)
    }

    func testAmountStringUsesDotDecimal() {
        XCTAssertEqual(RoomExtrasService.amountString(12), "12.00")
        XCTAssertEqual(RoomExtrasService.amountString(12.5), "12.50")
    }

    func testEndpointConstantsMatchBackend() {
        XCTAssertEqual(API.RoomBackdrop.list, "direct/directSeeding/backdropList")
        XCTAssertEqual(API.RoomBackdrop.fallbackList, "direct/directBackdrop/list")
        XCTAssertEqual(API.RoomBackdrop.set, "direct/directSeeding/setBackdrop")
        XCTAssertEqual(API.RoomMusic.library, "music/music/musicList")
        XCTAssertEqual(API.RoomMusic.playlist, "music/music/playMusicList")
        XCTAssertEqual(API.RoomMusic.start, "music/music/startPlay")
        XCTAssertEqual(API.RoomMusic.stop, "music/music/stopPlay")
        XCTAssertEqual(API.RoomKTV.order, "direct/directOriginal/clickOriginal")
        XCTAssertEqual(API.RoomKTV.startSing, "direct/directOriginal/startSing")
        XCTAssertEqual(API.RoomKTV.stopSing, "direct/directOriginal/stopSing")
        XCTAssertEqual(API.RoomAuction.detail, "direct/directPatApply/patDetail")
        XCTAssertEqual(API.RoomAuction.initiate, "direct/directPatApply/initiatePat")
        XCTAssertEqual(API.RoomHeart.list, "direct/directHeartRate/getPage")
        XCTAssertEqual(API.RoomType.update, "direct/directSeedingType/updateSeedingType")
        XCTAssertEqual(API.RoomType.toKtv, "direct/directSeedingType/toKtv")
        XCTAssertEqual(API.RoomType.toDuet, "direct/directSeedingType/toDuet")
        XCTAssertEqual(API.RoomGame.list, "direct/directGame/list")
        XCTAssertEqual(API.RoomScreen.clear, "direct/directSeeding/clearAllIngate")
        XCTAssertEqual(API.RoomScreen.clearGiftNum, "direct/directSeeding/clearAllGiftNum")
    }
}
