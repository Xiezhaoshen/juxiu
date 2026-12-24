import XCTest
@testable import JuxiuLive

final class RoomPKAndHeartTests: XCTestCase {

    func testPKRoomParsing() {
        let room = PKRoomSummary(JSONObject([
            "id": "r1",
            "title": "直播间A",
            "userId": "u1",
            "nickname": "主播A",
            "userAvatar": "https://example.com/a.png",
            "directType": 1
        ]))
        XCTAssertEqual(room.id, "r1")
        XCTAssertEqual(room.title, "直播间A")
        XCTAssertEqual(room.userId, "u1")
        XCTAssertEqual(room.nickname, "主播A")
        XCTAssertEqual(room.directType, 1)
    }

    func testPKCauseParsing() {
        let cause = PKCause(JSONObject(["id": "c1", "causeName": "网络异常"]))
        XCTAssertEqual(cause.id, "c1")
        XCTAssertEqual(cause.name, "网络异常")
        XCTAssertEqual(PKCause(JSONObject([:])).name, "原因")
    }

    func testHeartInfoParsing() {
        let info = RoomHeartInfo(JSONObject([
            "stage": 2,
            "residueTime": "00:30",
            "result": "1",
            "heartRateValue": ["10", "20"]
        ]))
        XCTAssertEqual(info.stage, 2)
        XCTAssertEqual(info.residueTime, "00:30")
        XCTAssertEqual(info.result, "1")
        XCTAssertEqual(info.heartRateValues, ["10", "20"])
    }

    func testPKAndHeartPaths() {
        XCTAssertEqual(API.RoomPK.invite, "direct/directPkRecord/inviteDirectPK")
        XCTAssertEqual(API.RoomPK.audit, "direct/directPkRecord/auditRoomPK")
        XCTAssertEqual(API.RoomPK.cancel, "direct/directPkRecord/cancelRoomPK")
        XCTAssertEqual(API.RoomPK.finish, "direct/directPkRecord/finalPenalty")
        XCTAssertEqual(API.RoomPK.current, "direct/directPkRecord/getDirectPkRecord")
        XCTAssertEqual(API.RoomPK.roomList, "direct/directPkRecord/pkDirectList")
        XCTAssertEqual(API.RoomPK.start, "direct/directPkRecord/startPK")
        XCTAssertEqual(API.RoomPK.causes, "direct/directPkCause/list")
        XCTAssertEqual(API.RoomHeart.start, "direct/directHeartRate/startHeartConnect")
        XCTAssertEqual(API.RoomHeart.info, "direct/directHeartRate/queryDirectOtherInfo")
        XCTAssertEqual(API.RoomHeart.set, "direct/directHeartRate/setHeartRate")
        XCTAssertEqual(API.RoomHeart.handFailed, "direct/directHeartRate/handFailed")
        XCTAssertEqual(API.RoomHeart.delete, "direct/directHeartRate/deleteHeartRate")
    }
}
