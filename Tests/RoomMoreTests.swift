import XCTest
@testable import JuxiuLive

final class RoomMoreTests: XCTestCase {

    func testDegreeCardParsing() {
        let card = RoomDegreeCard(JSONObject([
            "id": "c1",
            "cardName": "热度卡",
            "cardNum": "5",
            "heat": "100",
            "introduction": "增加热度",
            "cardUrl": "https://example.com/card.png"
        ]))
        XCTAssertEqual(card.id, "c1")
        XCTAssertEqual(card.name, "热度卡")
        XCTAssertEqual(card.count, 5)
        XCTAssertEqual(card.heat, "100")
        XCTAssertEqual(card.imageURL, "https://example.com/card.png")
    }

    func testLuckyBoxParsing() {
        let box = RoomLuckyBox(JSONObject([
            "id": "b1",
            "name": "幸运福袋",
            "price": "99",
            "image": "https://example.com/b.png"
        ]))
        XCTAssertEqual(box.id, "b1")
        XCTAssertEqual(box.name, "幸运福袋")
        XCTAssertEqual(box.price, "99")
        XCTAssertEqual(box.imageURL, "https://example.com/b.png")
    }

    func testRadioInfoParsing() {
        let info = RoomRadioInfo(JSONObject(["wheatPrice": "100", "wheatDuration": "7"]))
        XCTAssertEqual(info.price, "100")
        XCTAssertEqual(info.duration, "7")
    }

    func testRedPacketDetailParsing() {
        let detail = RedPacketDetail(JSONObject([
            "nickname": "小明",
            "avatar": "https://example.com/a.png",
            "integralNum": "12.5"
        ]))
        XCTAssertEqual(detail.nickname, "小明")
        XCTAssertEqual(detail.amount, 12.5, accuracy: 0.001)
        XCTAssertEqual(detail.avatar, "https://example.com/a.png")
    }

    func testMoreRoomPaths() {
        XCTAssertEqual(API.RoomManage.degreeCards, "direct/directSeeding/directDegreeCardList")
        XCTAssertEqual(API.RoomManage.useDegreeCard, "direct/directSeeding/useDirectDegreeCard")
        XCTAssertEqual(API.RoomManage.luckyBoxes, "direct/directSeeding/directLuckyBoxList")
        XCTAssertEqual(API.RoomManage.finishedOriginals, "direct/directOriginal/finalOriginalList")
        XCTAssertEqual(API.RoomManage.roomTypes, "direct/directSeedingType/list")
        XCTAssertEqual(API.RoomManage.directShowId, "direct/directSeeding/getDirectShowId")
        XCTAssertEqual(API.RoomManage.lastDirect, "direct/directSeeding/getLastDirect")
        XCTAssertEqual(API.RoomManage.recordDetails, "direct/directSeeding/directRecordDetails")
        XCTAssertEqual(API.RedPacket.details, "direct/directRedEnvelope/packetDetails")
    }
}
