import XCTest
@testable import JuxiuLive

/// 装扮过期逻辑的测试。
///
/// 算错的后果很具体:用户穿着过期装扮却以为还有效,或者明明没过期却提示已失效。
/// 这类问题用户一定会来投诉,而且很难复现。
final class DressItemTests: XCTestCase {

    private let now = DynamicPost.parse("2026-12-20 12:00:00")!

    private func item(_ dict: [String: Any]) -> DressItem {
        DressItem(JSONObject(dict))
    }

    private func date(_ string: String) -> String { string }

    // MARK: - 永久

    func testNoExpireMeansPermanent() {
        let dress = item(["id": "d1", "name": "永久头像框"])
        XCTAssertNil(dress.expireDate)
        XCTAssertFalse(dress.isExpired(now: now))
        XCTAssertNil(dress.remainingDays(now: now))
        XCTAssertEqual(dress.expireText(now: now), "永久")
    }

    func testZeroDateTreatedAsPermanent() {
        // 后端用 0000-00-00 表示永久的脏数据
        let dress = item(["expireTime": "0000-00-00 00:00:00"])
        XCTAssertNil(dress.expireDate, "0000 开头的日期应视为永久")
        XCTAssertEqual(dress.expireText(now: now), "永久")
    }

    func testUnparsableExpireTreatedAsPermanent() {
        let dress = item(["expireTime": "长期有效"])
        XCTAssertNil(dress.expireDate)
        XCTAssertEqual(dress.expireText(now: now), "永久")
    }

    // MARK: - 剩余天数

    func testRemainingDays() {
        let dress = item(["expireTime": "2026-12-23 12:00:00"])
        XCTAssertEqual(dress.remainingDays(now: now), 3)
    }

    func testRemainingDaysCeiling() {
        // 还剩 0.5 天,应显示为 1 天而不是 0 天
        let dress = item(["expireTime": "2026-12-21 00:00:00"])
        XCTAssertEqual(dress.remainingDays(now: now), 1)
        XCTAssertEqual(dress.expireText(now: now), "今天到期")
    }

    func testRemainingDaysExpired() {
        let dress = item(["expireTime": "2026-12-19 12:00:00"])
        XCTAssertEqual(dress.remainingDays(now: now), 0)
        XCTAssertTrue(dress.isExpired(now: now))
        XCTAssertEqual(dress.expireText(now: now), "已过期")
    }

    func testExpiringExactlyNowIsExpired() {
        let dress = item(["expireTime": "2026-12-20 12:00:00"])
        XCTAssertTrue(dress.isExpired(now: now), "到期时刻即视为过期")
    }

    // MARK: - 文案

    func testExpireTextDays() {
        XCTAssertEqual(item(["expireTime": "2026-12-25 12:00:00"]).expireText(now: now), "剩余 5 天")
    }

    func testExpireTextMonths() {
        // 60 天 → 约 2 个月
        XCTAssertEqual(item(["expireTime": "2027-02-18 12:00:00"]).expireText(now: now), "剩余约 2 个月")
    }

    func testExpireTextBoundary30Days() {
        // 30 天应该开始用「月」而不是「30 天」
        XCTAssertEqual(item(["expireTime": "2027-01-19 12:00:00"]).expireText(now: now), "剩余约 1 个月")
    }

    // MARK: - 能否穿戴

    func testCanWearNormal() {
        let dress = item(["type": 3, "isOwn": true, "expireTime": "2027-01-01 00:00:00"])
        XCTAssertTrue(dress.canWear(now: now))
    }

    func testCannotWearWhenNotOwned() {
        let dress = item(["type": 3, "isOwn": false])
        XCTAssertFalse(dress.canWear(now: now), "没拥有的装扮不能穿")
    }

    func testCannotWearWhenExpired() {
        let dress = item(["type": 3, "isOwn": true, "expireTime": "2026-01-01 00:00:00"])
        XCTAssertFalse(dress.canWear(now: now), "过期的装扮不能穿")
    }

    func testCannotWearGift() {
        let dress = item(["type": 1, "isOwn": true])
        XCTAssertFalse(dress.canWear(now: now), "礼物不是可穿戴品类")
    }

    func testCannotWearPrettyNumber() {
        let dress = item(["type": 4, "isOwn": true])
        XCTAssertFalse(dress.canWear(now: now), "靓号不是可穿戴品类")
    }

    // MARK: - 类型

    func testKindMapping() {
        XCTAssertEqual(item(["type": 1]).type, .gift)
        XCTAssertEqual(item(["type": 2]).type, .mount)
        XCTAssertEqual(item(["type": 3]).type, .dress)
        XCTAssertEqual(item(["type": 4]).type, .prettyNumber)
        XCTAssertEqual(item(["type": 5]).type, .nameplate)
        XCTAssertEqual(item(["type": 6]).type, .homepage)
        XCTAssertEqual(item([:]).type, .dress, "缺 type 时按装扮处理")
        XCTAssertEqual(item(["type": 99]).type, .dress, "未知 type 也按装扮处理")
    }

    func testWearableKinds() {
        XCTAssertFalse(DressItem.Kind.gift.isWearable)
        XCTAssertFalse(DressItem.Kind.prettyNumber.isWearable)
        XCTAssertTrue(DressItem.Kind.mount.isWearable)
        XCTAssertTrue(DressItem.Kind.dress.isWearable)
        XCTAssertTrue(DressItem.Kind.nameplate.isWearable)
        XCTAssertTrue(DressItem.Kind.homepage.isWearable)
    }

    func testKindTitles() {
        XCTAssertEqual(DressItem.Kind.mount.title, "座驾")
        XCTAssertEqual(DressItem.Kind.nameplate.title, "铭牌")
    }

    // MARK: - 基本字段

    func testBasicFields() {
        let dress = item([
            "id": "d9",
            "goodsName": "星河头像框",
            "image": "https://a.com/x.png",
            "isWear": 1,
            "price": 1200
        ])

        XCTAssertEqual(dress.id, "d9")
        XCTAssertEqual(dress.name, "星河头像框")
        XCTAssertEqual(dress.image, "https://a.com/x.png")
        XCTAssertTrue(dress.isWearing)
        XCTAssertEqual(dress.price, 1200, accuracy: 0.001)
    }
}
