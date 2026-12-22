import XCTest
@testable import JuxiuLive

final class GoodsShopTests: XCTestCase {

    func testPriceOption() {
        let option = GoodsPriceOption(JSONObject([
            "id": "p1",
            "duration": 7,
            "price": 12.5,
            "oldPrice": 20
        ]))
        XCTAssertEqual(option.title, "7 天")
        XCTAssertEqual(option.priceText, "¥12.50")
        XCTAssertEqual(option.oldPrice, 20)
    }

    func testGoodsParsing() {
        let goods = GoodsItem(JSONObject([
            "id": "g1",
            "name": "玫瑰座驾",
            "type": 2,
            "dressType": 1,
            "price": 99,
            "isCycle": 1,
            "cycleTime": 30,
            "priceList": [
                ["id": "p1", "duration": 7, "price": 30],
                ["id": "p2", "duration": 30, "price": 90]
            ]
        ]))
        XCTAssertEqual(goods.id, "g1")
        XCTAssertEqual(goods.name, "玫瑰座驾")
        XCTAssertEqual(goods.type, 2)
        XCTAssertEqual(goods.priceList.count, 2)
        XCTAssertEqual(goods.minimumPrice, 30)
        XCTAssertEqual(goods.priceText, "¥30.00")
        XCTAssertEqual(goods.durationText, "30 天")
    }

    func testGoodsWithoutPriceList() {
        let goods = GoodsItem(JSONObject(["id": "g2", "price": 50, "isCycle": 0]))
        XCTAssertTrue(goods.priceList.isEmpty)
        XCTAssertEqual(goods.minimumPrice, 50)
        XCTAssertEqual(goods.durationText, "永久")
    }

    func testCategoryParsing() {
        let category = GoodsCategory(JSONObject([
            "typeName": "装扮",
            "type": 3,
            "dressType": 1,
            "typeImage": "https://example.com/c.png",
            "goodsList": [
                ["id": "g1", "name": "头像框", "price": 10]
            ]
        ]))
        XCTAssertEqual(category.typeName, "装扮")
        XCTAssertEqual(category.type, 3)
        XCTAssertEqual(category.dressType, 1)
        XCTAssertEqual(category.goods.count, 1)
        XCTAssertEqual(category.goods.first?.name, "头像框")
    }
}
