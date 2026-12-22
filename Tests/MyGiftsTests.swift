import XCTest
@testable import JuxiuLive

/// 我的礼物(点亮 / 未点亮)解析测试。
final class MyGiftsTests: XCTestCase {

    func testEndpointPaths() {
        XCTAssertEqual(API.MyGifts.lit, "goods/goodsDonate/donateLightenGoodslist")
        XCTAssertEqual(API.MyGifts.unlit, "goods/goodsDonate/donateUnLightenGoodslist")
        XCTAssertEqual(API.MyGifts.lightenNum, "goods/goodsDonate/getLightenNum")
        XCTAssertEqual(MyGiftKind.lit.path, API.MyGifts.lit)
        XCTAssertEqual(MyGiftKind.unlit.path, API.MyGifts.unlit)
    }

    func testListParametersUseRealUserId() {
        let params = MyGiftsService.parameters(toUserId: "u1", page: 2, pageSize: 30)
        XCTAssertEqual(params["toUserId"], "u1", "后端只认 toUserId,不认 Android 传来的 type")
        XCTAssertEqual(params["pageNum"], "2")
        XCTAssertEqual(params["pageSize"], "30")
        XCTAssertNil(params["type"])
    }

    func testParseDonateGoodsVo() {
        let item = MyGiftItem(JSONObject([
            "goodsId": "g1",
            "goodsImage": "https://example.com/g1.png",
            "goodsImageEffects": "https://example.com/g1.svga",
            "goodsName": "玫瑰",
            "goodsNum": 12
        ]))

        XCTAssertEqual(item.goodsId, "g1")
        XCTAssertEqual(item.name, "玫瑰")
        XCTAssertEqual(item.image, "https://example.com/g1.png")
        XCTAssertEqual(item.count, 12)
        XCTAssertEqual(item.countText, "x12")
    }

    func testPayloadAcceptsArrayAndRowsObject() throws {
        let arrayJSON = #"[{"goodsId":"g1","goodsName":"玫瑰","goodsNum":3}]"#
        let arrayPayload = try JSONDecoder().decode(
            MyGiftListPayload.self,
            from: Data(arrayJSON.utf8)
        )
        XCTAssertEqual(arrayPayload.items.count, 1)
        XCTAssertEqual(arrayPayload.items.first?.count, 3)

        let rowsJSON = #"{"rows":[{"goodsId":"g2","goodsName":"跑车","goodsNum":1}],"total":1}"#
        let rowsPayload = try JSONDecoder().decode(
            MyGiftListPayload.self,
            from: Data(rowsJSON.utf8)
        )
        XCTAssertEqual(rowsPayload.items.count, 1)
        XCTAssertEqual(rowsPayload.items.first?.name, "跑车")
    }

    func testLightenCounts() {
        let counts = MyGiftLightenCounts(JSONObject([
            "lightGoodsNum": 7,
            "unLightGoodsNum": 3
        ]))
        XCTAssertEqual(counts.litCount, 7)
        XCTAssertEqual(counts.unlitCount, 3)
        XCTAssertEqual(counts.count(for: .lit), 7)
        XCTAssertEqual(counts.count(for: .unlit), 3)
    }

    func testEmptyFallbacks() {
        let item = MyGiftItem(JSONObject([:]))
        XCTAssertEqual(item.name, "礼物")
        XCTAssertEqual(item.count, 0)
        XCTAssertEqual(MyGiftKind.unlit.emptyText, "全部礼物都已点亮")
    }
}
