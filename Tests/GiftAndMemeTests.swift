import XCTest
@testable import JuxiuLive

final class GiftAndMemeTests: XCTestCase {

    func testMemeParsing() {
        let item = MemeItem(JSONObject([
            "id": "m1",
            "name": "开心",
            "image": "https://example.com/m.png",
            "type": 1
        ]))
        XCTAssertEqual(item.id, "m1")
        XCTAssertEqual(item.name, "开心")
        XCTAssertEqual(item.type, 1)
        XCTAssertNotNil(item.imageURL)
    }

    func testMemePaths() {
        XCTAssertEqual(API.Meme.list, "meme/meme/list")
        XCTAssertEqual(API.Meme.add, "meme/meme/addMeme")
        XCTAssertEqual(API.Meme.delete, "meme/meme/deleteBatch")
    }

    func testGiftFirstGoodsParsing() {
        let item = GiftFirstGoods(JSONObject([
            "id": "g1",
            "goodsId": "100",
            "goodsName": "首充礼盒",
            "goodsNum": "3",
            "dayNum": "7",
            "goodsImage": "https://example.com/g.png"
        ]))
        XCTAssertEqual(item.goodsId, "100")
        XCTAssertEqual(item.name, "首充礼盒")
        XCTAssertEqual(item.goodsNum, 3)
        XCTAssertEqual(item.dayNum, 7)
    }

    func testGiftWealAndNamingParsing() {
        let weal = GiftWealItem(JSONObject([
            "id": "w1",
            "goodsName": "跑车",
            "gainGoodsName": "返利",
            "integralNum": "520",
            "gainDayNum": "30",
            "gainType": "1"
        ]))
        XCTAssertEqual(weal.goodsName, "跑车")
        XCTAssertEqual(weal.gainGoodsName, "返利")
        XCTAssertEqual(weal.integralNum, "520")
        XCTAssertEqual(weal.gainDayNum, 30)

        let naming = GiftNamingLog(JSONObject([
            "id": "n1",
            "goodsName": "冠名礼物",
            "namingName": "我的冠名",
            "startDate": "2026-01-01",
            "endDate": "2026-01-31"
        ]))
        XCTAssertEqual(naming.namingName, "我的冠名")
        XCTAssertEqual(naming.endDate, "2026-01-31")
    }

    func testBestGiftVerifyParsing() {
        let item = BestGiftVerifyItem(JSONObject([
            "relationId": "r1",
            "relationName": "挚友",
            "toUserId": "u2",
            "userId": "u1",
            "applyStatus": "1"
        ]))
        XCTAssertEqual(item.relationId, "r1")
        XCTAssertEqual(item.relationName, "挚友")
        XCTAssertEqual(item.applyStatus, 1)
    }

    func testGiftActivityPaths() {
        XCTAssertEqual(API.GiftActivity.firstGoods, "goods/goodsFirst/firstGoodsList")
        XCTAssertEqual(API.GiftActivity.sendNums, "goods/goodsSendNum/list")
        XCTAssertEqual(API.GiftActivity.wealList, "goods/goodsWeal/goodsWealList")
        XCTAssertEqual(API.GiftActivity.namingList, "goods/goodsNamingLog/namingListBy")
        XCTAssertEqual(API.GiftActivity.giveLuckyBox, "goods/goodsLuckyBox/giveLuckyBox")
        XCTAssertEqual(API.GiftActivity.bestApply, "goods/goods/bestApply")
        XCTAssertEqual(API.GiftActivity.bestGiftVerify, "goods/goods/giveBestGiftVer")
    }

    func testGuildRoomBillParsing() {
        let bill = GuildRoomBill(JSONObject([
            "id": "b1",
            "userId": "u1",
            "showId": "666",
            "integralNumStr": "1000",
            "message": "送出礼物",
            "giftName": "跑车",
            "createDate": "2026-12-22"
        ]))
        XCTAssertEqual(bill.id, "b1")
        XCTAssertEqual(bill.integralNum, "1000")
        XCTAssertEqual(bill.giftName, "跑车")
        XCTAssertEqual(bill.createDate, "2026-12-22")
        XCTAssertEqual(GuildRoomBillType.allCases.map(\.rawValue), [0, 1, 2, 3, 4, 5])
        XCTAssertEqual(GuildRoomBillType.thisMonth.title, "本月")
    }

    func testGuildExtraPaths() {
        XCTAssertEqual(API.GuildExtra.roomBills, "union/union/unionRoomBillList")
        XCTAssertEqual(API.GuildExtra.giveCoin, "union/union/giveCoin")
    }

    func testGuildRoomBillExpansion() throws {
        let json = """
        {"rows":[{"createDate":"2026-12-22","budgetList":[
            {"id":"b1","integralNumStr":"10","giftName":"礼物A"},
            {"id":"b2","integralNumStr":"20","giftName":"礼物B"}
        ]}],"total":1}
        """
        let page = try JSONDecoder().decode(PageResult<JSONObject>.self, from: Data(json.utf8))
        XCTAssertEqual(page.items.count, 1)
        let budgets = page.items[0].array("budgetList") ?? []
        XCTAssertEqual(budgets.count, 2)
        XCTAssertEqual(GuildRoomBill(budgets[0]).integralNum, "10")
    }
}
