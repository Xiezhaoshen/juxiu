import XCTest
@testable import JuxiuLive

final class WishlistTests: XCTestCase {

    func testWishParse() {
        let item = WishItem(JSONObject([
            "id": "w1",
            "goodsId": "g1",
            "image": "https://example.com/g.png",
            "name": "玫瑰",
            "price": 10,
            "wishNum": 50,
            "nowNum": 20
        ]))
        XCTAssertEqual(item.id, "w1")
        XCTAssertEqual(item.name, "玫瑰")
        XCTAssertEqual(item.wishNum, 50)
        XCTAssertEqual(item.nowNum, 20)
        XCTAssertEqual(item.remaining, 30)
        XCTAssertFalse(item.isCompleted)
        XCTAssertEqual(item.progress, 0.4, accuracy: 0.0001)
        XCTAssertEqual(item.progressText, "已收到 20/50")
        XCTAssertEqual(item.totalValue, 500)
    }

    func testWishCompletedAndOverflow() {
        let item = WishItem(id: "w2", goodsId: "g2", image: nil,
                            name: "跑车", price: 100, wishNum: 10, nowNum: 12)
        XCTAssertTrue(item.isCompleted)
        XCTAssertEqual(item.remaining, 0)
        XCTAssertEqual(item.progress, 1)
    }

    func testZeroWishNum() {
        let item = WishItem(id: "w3", goodsId: "g3", image: nil,
                            name: "礼物", price: 1, wishNum: 0, nowNum: 0)
        XCTAssertEqual(item.progress, 0)
        XCTAssertEqual(item.remaining, 0)
        XCTAssertFalse(item.isCompleted)
    }

    func testCountValidation() {
        XCTAssertNil(WishlistValidator.validateCount("10"))
        XCTAssertEqual(WishlistValidator.validateCount("10"), 10)
        XCTAssertNil(WishlistValidator.validateCount(""))
        XCTAssertNil(WishlistValidator.validateCount("abc"))
        XCTAssertNil(WishlistValidator.validateCount("0"))
        XCTAssertNil(WishlistValidator.validateCount("10001"))
        XCTAssertNil(WishlistValidator.validateCount("-5"))

        XCTAssertNil(WishlistValidator.validate(count: 1))
        XCTAssertNil(WishlistValidator.validate(count: 10000))
        XCTAssertEqual(WishlistValidator.validate(count: 0), .invalidCount)
        XCTAssertEqual(WishlistValidator.validate(count: 10001), .countTooLarge)
    }
}
