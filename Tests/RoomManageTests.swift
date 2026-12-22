import XCTest
@testable import JuxiuLive

final class RoomManageTests: XCTestCase {

    func testEmceeParsing() {
        let emcee = RoomEmcee(JSONObject([
            "id": "u1",
            "nickname": "管理员A",
            "userAvatar": "https://example.com/a.png",
            "showId": "123"
        ]))
        XCTAssertEqual(emcee.userId, "u1")
        XCTAssertEqual(emcee.nickname, "管理员A")
        XCTAssertEqual(emcee.avatar, "https://example.com/a.png")
        XCTAssertEqual(emcee.showId, "123")
    }

    func testBannedUserParsing() {
        let user = RoomBannedUser(JSONObject([
            "userId": "u2",
            "nickName": "观众B",
            "createTime": "2026-12-22 20:00:00"
        ]))
        XCTAssertEqual(user.userId, "u2")
        XCTAssertEqual(user.nickname, "观众B")
        XCTAssertEqual(user.bannedTime, "2026-12-22 20:00:00")
    }

    func testBannedDurationParsing() {
        let item = RoomBannedDuration(JSONObject(["id": "d1", "minuteNum": 10]))
        XCTAssertEqual(item.id, "d1")
        XCTAssertEqual(item.minuteNum, 10)
        XCTAssertEqual(item.title, "10 分钟")
        XCTAssertEqual(RoomBannedDuration(JSONObject(["id": "d2"])).title, "未知时长")
    }

    func testWaterOverviewParsing() {
        let overview = RoomWaterOverview(JSONObject([
            "dayDiamondNum": "10",
            "yesterDiamondNum": "20",
            "weekDiamondNum": "30",
            "lastWeekDiamondNum": "40",
            "monthDiamondNum": "50",
            "lastMonthDiamondNum": "60"
        ]))
        XCTAssertEqual(overview.today, "10")
        XCTAssertEqual(overview.yesterday, "20")
        XCTAssertEqual(overview.thisWeek, "30")
        XCTAssertEqual(overview.lastWeek, "40")
        XCTAssertEqual(overview.thisMonth, "50")
        XCTAssertEqual(overview.lastMonth, "60")
    }

    func testWaterRecordParsing() {
        let record = RoomWaterRecord(JSONObject([
            "userId": "u3",
            "nickname": "主播C",
            "showId": "888",
            "diamondNum": "1,200"
        ]))
        XCTAssertEqual(record.userId, "u3")
        XCTAssertEqual(record.nickname, "主播C")
        XCTAssertEqual(record.diamondNum, "1,200")
    }

    func testWaterTypes() {
        XCTAssertEqual(RoomWaterType.allCases.map(\.rawValue), [1, 2, 3, 4, 5, 6])
        XCTAssertEqual(RoomWaterType.today.title, "今日")
        XCTAssertEqual(RoomWaterType.lastMonth.title, "上月")
    }

    func testRoomManagePaths() {
        XCTAssertEqual(API.RoomManage.settings, "direct/directSeeding/chatRoomSettings")
        XCTAssertEqual(API.RoomManage.emceeList, "direct/directSeeding/emceeList")
        XCTAssertEqual(API.RoomManage.addEmcee, "direct/directSeeding/addEmcee")
        XCTAssertEqual(API.RoomManage.emceeDown, "direct/directSeeding/emceeDown")
        XCTAssertEqual(API.RoomManage.bannedList, "direct/directSeeding/bannedDirectList")
        XCTAssertEqual(API.RoomManage.bannedDurations, "direct/directBannedDuration/list")
        XCTAssertEqual(API.RoomManage.water, "direct/directSeeding/roomWater")
        XCTAssertEqual(API.RoomManage.waterList, "direct/directSeeding/roomWaterList")
        XCTAssertEqual(API.RoomManage.clearUserGiftNum, "direct/directSeeding/clearUserGiftNum")
        XCTAssertEqual(API.RoomManage.recordChat, "direct/directSeeding/recordRoomChat")
        XCTAssertEqual(API.RoomManage.sendTrumpet, "direct/directSeeding/sendTrumpetMsg")
    }
}
