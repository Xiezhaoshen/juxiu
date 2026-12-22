import XCTest
@testable import JuxiuLive

final class GameCenterTests: XCTestCase {

    func testTrigonalGameParsing() {
        let game = TrigonalGameItem(JSONObject([
            "id": "1",
            "gameId": "g-100",
            "name": "狼人杀",
            "icon": "https://example.com/g.png",
            "isTrigonal": 1,
            "type": 2,
            "status": 0
        ]))
        XCTAssertEqual(game.id, "1")
        XCTAssertEqual(game.gameId, "g-100")
        XCTAssertEqual(game.name, "狼人杀")
        XCTAssertEqual(game.isTrigonal, 1)
        XCTAssertTrue(game.isAvailable)
    }

    func testGameWheatParsing() {
        let seat = GameWheatSeat(JSONObject([
            "id": "s1",
            "userId": "u1",
            "nickname": "小明",
            "barleyNum": 3,
            "isOpen": 1
        ]))
        XCTAssertEqual(seat.userId, "u1")
        XCTAssertEqual(seat.nickname, "小明")
        XCTAssertEqual(seat.barleyNum, 3)
        XCTAssertTrue(seat.isOpen)
    }

    func testTurnplateParsing() {
        let plate = TurnplateItem(JSONObject([
            "id": "t1",
            "name": "幸运大转盘",
            "goldNum": "10",
            "isStart": 1,
            "turnplateGoodsList": [
                ["name": "金币"],
                ["name": "礼物"]
            ] as [[String: Any]]
        ]))
        XCTAssertEqual(plate.id, "t1")
        XCTAssertEqual(plate.goldNum, "10")
        XCTAssertTrue(plate.isStart)
        XCTAssertEqual(plate.prizeNames, ["金币", "礼物"])
    }

    func testTurnplateGoldCount() {
        let count = TurnplateGoldCount(JSONObject(["id": "c1", "count": 2, "goldNum": 50]))
        XCTAssertEqual(count.count, 2)
        XCTAssertEqual(count.goldNum, 50)
    }

    func testQualificationParsing() {
        let item = QualificationItem(JSONObject([
            "id": "q1",
            "name": "营业执照",
            "content": "提供营业执照照片",
            "sort": 1
        ]))
        XCTAssertEqual(item.id, "q1")
        XCTAssertEqual(item.name, "营业执照")
        XCTAssertEqual(item.content, "提供营业执照照片")
        XCTAssertEqual(item.sort, 1)
    }

    func testBestFriendRelationId() {
        let relation = BestFriendRelation(JSONObject([
            "relationId": "r1",
            "userId": "u2",
            "userName": "好友",
            "dayNum": 30
        ]))
        XCTAssertEqual(relation.relationId, "r1")
        XCTAssertEqual(relation.userId, "u2")
        XCTAssertEqual(relation.userName, "好友")
    }

    func testGameAndMiscPaths() {
        XCTAssertEqual(API.RoomGameCenter.list, "trigonal/trigonalGame/list")
        XCTAssertEqual(API.RoomGameCenter.rightList, "trigonal/trigonalGame/rightList")
        XCTAssertEqual(API.RoomGameCenter.start, "trigonal/trigonalGame/startGame")
        XCTAssertEqual(API.RoomGameCenter.stop, "trigonal/trigonalGame/stopGame")
        XCTAssertEqual(API.RoomGameCenter.over, "trigonal/trigonalGame/overGame")
        XCTAssertEqual(API.RoomGameCenter.wheatList, "trigonal/trigonalGame/gameParleyList")
        XCTAssertEqual(API.RoomGameCenter.upWheat, "trigonal/trigonalGame/upGameWheat")
        XCTAssertEqual(API.RoomGameCenter.downWheat, "trigonal/trigonalGame/downGameWheat")
        XCTAssertEqual(API.RoomGameCenter.openWheat, "trigonal/trigonalGame/openGameWheat")
        XCTAssertEqual(API.RoomGameCenter.shutWheat, "trigonal/trigonalGame/shutGameWheat")
        XCTAssertEqual(API.RoomTurnplate.current, "turnplate/turnplate/getTurnplate")
        XCTAssertEqual(API.RoomTurnplate.list, "turnplate/turnplate/getTurnplateList")
        XCTAssertEqual(API.RoomTurnplate.goldCounts, "turnplate/turnplateGoodsLog/goldlist")
        XCTAssertEqual(API.RoomTurnplate.lottery, "turnplate/turnplateGoodsLog/lottery")
        XCTAssertEqual(API.RoomTurnplate.records, "turnplate/turnplateGoodsLog/myList")
        XCTAssertEqual(API.Qualification.list, "qualification/qualification/list")
        XCTAssertEqual(API.RandomNickname.get, "random/randomNickname/getRandomNickname")
        XCTAssertEqual(API.UploadSign.qcloud, "common/getQcloudSign")
        XCTAssertEqual(API.UploadSign.sts, "common/getStsSignature")
    }
}
