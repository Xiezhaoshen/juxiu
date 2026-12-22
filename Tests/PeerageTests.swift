import XCTest
@testable import JuxiuLive

/// 爵位模型测试。
///
/// 重点是两个「后端格式不干净」的字段:`month_num`(月数选项)与
/// `equity_type`(权益列表),它们既可能是数组也可能是分隔字符串。
final class PeerageTests: XCTestCase {

    private func peerage(_ dict: [String: Any]) -> Peerage {
        Peerage(JSONObject(dict))
    }

    // MARK: - 基本字段

    func testBasicFields() {
        let item = peerage([
            "id": "p1",
            "name": "公爵",
            "level": 3,
            "integralNum": 5000,
            "icon": "https://a.com/p.png"
        ])

        XCTAssertEqual(item.id, "p1")
        XCTAssertEqual(item.name, "公爵")
        XCTAssertEqual(item.level, 3)
        XCTAssertEqual(item.price, 5000, accuracy: 0.001)
        XCTAssertEqual(item.icon, "https://a.com/p.png")
    }

    func testFallbacks() {
        let item = peerage([:])
        XCTAssertEqual(item.name, "爵位")
        XCTAssertEqual(item.price, 0, accuracy: 0.001)
        XCTAssertNil(item.icon)
    }

    // MARK: - 月数选项

    func testMonthOptionsFromArray() {
        XCTAssertEqual(peerage(["monthNum": [3, 1, 12]]).monthOptions, [1, 3, 12],
                       "应排序后再用")
    }

    func testMonthOptionsFromString() {
        XCTAssertEqual(peerage(["monthNum": "1,3,12"]).monthOptions, [1, 3, 12])
        XCTAssertEqual(peerage(["monthNum": "1，3"]).monthOptions, [1, 3], "全角逗号也要认")
    }

    func testMonthOptionsFallback() {
        // 缺失时应给一个默认值,不能返回空数组(否则购买页没有可选项)
        XCTAssertEqual(peerage([:]).monthOptions, [1])
    }

    func testMonthOptionsFiltersInvalid() {
        XCTAssertEqual(peerage(["monthNum": "0,-1,3,abc"]).monthOptions, [3])
    }

    // MARK: - 权益

    func testRightsFromString() {
        let item = peerage(["equityType": "进场特效,专属铭牌,礼物折扣"])
        XCTAssertEqual(item.rights, ["进场特效", "专属铭牌", "礼物折扣"])
    }

    func testRightsFromArray() {
        let item = peerage(["equityType": ["进场特效", "专属铭牌"]])
        XCTAssertEqual(item.rights.count, 2)
    }

    func testRightsEmpty() {
        XCTAssertTrue(peerage([:]).rights.isEmpty)
        XCTAssertTrue(peerage(["equityType": " , , "]).rights.isEmpty)
    }

    func testRightsSeparators() {
        XCTAssertEqual(peerage(["equityType": "A|B、C"]).rights, ["A", "B", "C"])
    }

    // MARK: - IAP 商品

    func testProductIdMissingMeansCannotPurchase() {
        // 后端目前没有爵位的 IAP 商品 ID,客户端不能假装能买
        let item = peerage(["id": "p1"])
        XCTAssertNil(item.iapProductId)
        XCTAssertFalse(item.canPurchase, "没有商品 ID 时不允许发起购买")
    }

    func testProductIdPresent() {
        let item = peerage(["id": "p1", "productId": "com.juxiu.peerage.duke"])
        XCTAssertEqual(item.iapProductId, "com.juxiu.peerage.duke")
        XCTAssertTrue(item.canPurchase)
    }

    // MARK: - 展示

    func testPriceText() {
        XCTAssertEqual(peerage(["integralNum": 500]).priceText, "500 金币")
        XCTAssertEqual(peerage(["integralNum": 1200]).priceText, "1,200 金币")
        XCTAssertEqual(peerage(["integralNum": 50000]).priceText, "5万 金币")
    }

    func testMonthlyPriceText() {
        let item = peerage(["integralNum": 1200, "monthNum": "1,3,12"])
        XCTAssertEqual(item.monthlyPriceText, "1,200 / 月", "按最低月数折算")
    }

    func testMonthlyPriceTextNilWhenNoPrice() {
        XCTAssertNil(peerage([:]).monthlyPriceText)
    }

    // MARK: - 线上 myPeerageBuy 的真实返回结构

    func testLivePeerageShape() {
        let item = peerage([
            "id": "p2",
            "name": "Duke",
            "image": "https://a.com/p2.png",
            "price": 1200,
            "sort": 2,
            "isBuy": 1,
            "expireTime": "2027-01-01",
            "equitieList": [
                ["title": "Rights A"] as [String: Any],
                ["title": "Rights B"] as [String: Any],
                ["name": "Rights C"] as [String: Any]
            ],
            "onePeerageMonth": 3,
            "onePeerageRatio": 10
        ])

        XCTAssertEqual(item.id, "p2")
        XCTAssertEqual(item.price, 1200, accuracy: 0.001)
        XCTAssertEqual(item.level, 2)
        XCTAssertTrue(item.isBought)
        XCTAssertEqual(item.expireTime, "2027-01-01")
        XCTAssertEqual(item.rights, ["Rights A", "Rights B", "Rights C"])
        XCTAssertNil(item.iapProductId)
        XCTAssertFalse(item.canPurchase)
    }

    func testNotBoughtByDefault() {
        XCTAssertFalse(peerage(["id": "p3"]).isBought)
    }
}
