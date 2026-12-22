import XCTest
@testable import JuxiuLive

final class RoomStockWordsTests: XCTestCase {

    func testParseStockWord() {
        let word = RoomStockWord(JSONObject([
            "id": "s1",
            "userId": "u1",
            "word": "主播好",
            "createTime": "2026-12-22 20:00:00"
        ]))
        XCTAssertEqual(word.id, "s1")
        XCTAssertEqual(word.userId, "u1")
        XCTAssertEqual(word.word, "主播好")
        XCTAssertEqual(word.createTime, "2026-12-22 20:00:00")
    }

    func testValidatorTrimsAndRejectsEmpty() {
        XCTAssertEqual(RoomStockWordValidator.normalized("  点歌  \n"), "点歌")
        XCTAssertNil(RoomStockWordValidator.normalized("   "))
        XCTAssertNil(RoomStockWordValidator.normalized("\n"))
    }

    func testEndpointPaths() {
        XCTAssertEqual(API.RoomStockWord.list, "direct/directStockWord/stockList")
        XCTAssertEqual(API.RoomStockWord.add, "direct/directStockWord/addStock")
        XCTAssertEqual(API.RoomStockWord.update, "direct/directStockWord/editStock")
        XCTAssertEqual(API.RoomStockWord.delete, "direct/directStockWord/deleteStock")
    }
}
