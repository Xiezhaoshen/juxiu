import XCTest
@testable import JuxiuLive

final class RoomGiftRecordsTests: XCTestCase {

    func testRecordParsing() {
        let record = RoomGiftRecord(JSONObject([
            "id": "b1",
            "fromUserId": "u1",
            "sendUserName": "土豪A",
            "sendUserAvatar": "https://example.com/a.jpg",
            "userName": "主播B",
            "giftName": "玫瑰",
            "giftImage": "https://example.com/g.png",
            "giftNum": 3,
            "integralNum": 10,
            "showTime": "2026-12-22 16:00"
        ]))
        XCTAssertEqual(record.id, "b1")
        XCTAssertEqual(record.senderId, "u1")
        XCTAssertEqual(record.senderName, "土豪A")
        XCTAssertEqual(record.receiverName, "主播B")
        XCTAssertEqual(record.giftName, "玫瑰")
        XCTAssertEqual(record.giftNum, 3)
        XCTAssertEqual(record.amount, 10)
        XCTAssertEqual(record.title, "土豪A 送给 主播B")
        XCTAssertEqual(record.giftText, "玫瑰 × 3")
        XCTAssertEqual(record.amountText, "10 星钻")
    }

    func testDefaults() {
        let record = RoomGiftRecord(JSONObject([:]))
        XCTAssertEqual(record.giftNum, 1)
        XCTAssertEqual(record.senderName, "用户")
        XCTAssertEqual(record.receiverName, "主播")
    }
}
