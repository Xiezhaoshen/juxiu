import XCTest
@testable import JuxiuLive

/// 钱包补充页的纯逻辑测试:钻石明细解析、筛选参数、月份导航。
final class WalletExtrasTests: XCTestCase {

    private func record(_ dict: [String: Any]) -> DiamondBillRecord {
        DiamondBillRecord(JSONObject(dict))
    }

    // MARK: - 筛选

    func testFilterMapping() {
        XCTAssertNil(DiamondBillFilter.all.inOut, "全部不传 inOut")
        XCTAssertEqual(DiamondBillFilter.income.inOut, 1)
        XCTAssertEqual(DiamondBillFilter.expense.inOut, -1)
        XCTAssertEqual(DiamondBillFilter.allCases.map(\.title), ["全部", "收入", "支出"])
    }

    // MARK: - 流水解析

    func testDirectionAndAmount() {
        let income = record([
            "inOut": 1,
            "integralNum": 1200,
            "type": 2,
            "message": "礼物收益",
            "createTime": "2026-12-22 10:00:00"
        ])
        XCTAssertTrue(income.isIncome)
        XCTAssertEqual(income.amount, 1200, accuracy: 0.001)
        XCTAssertEqual(income.amountText, "+1,200")
        XCTAssertEqual(income.title, "礼物收益")
        XCTAssertEqual(income.time, "2026-12-22 10:00:00")

        let expense = record([
            "inOut": -1,
            "integralNum": 50,
            "type": 99
        ])
        XCTAssertFalse(expense.isIncome)
        XCTAssertEqual(expense.amount, 50, accuracy: 0.001)
        XCTAssertEqual(expense.amountText, "-50")
    }

    func testDirectionFallsBackToAmountSign() {
        XCTAssertTrue(record(["integralNum": 100]).isIncome)
        XCTAssertFalse(record(["integralNum": -100]).isIncome)
    }

    func testTypeNameFallback() {
        XCTAssertEqual(record(["type": 1]).typeName, "兑换金币")
        XCTAssertEqual(record(["type": 2]).typeName, "礼物收益")
        XCTAssertEqual(record(["type": 5]).typeName, "转化星钻")
        XCTAssertEqual(record(["type": 6]).typeName, "房主分成")
        XCTAssertEqual(record(["type": 8]).typeName, "歌单收益")
        XCTAssertEqual(record(["type": 10]).typeName, "钻石分销收益")
        XCTAssertEqual(record(["type": 99]).typeName, "提现")
        XCTAssertEqual(record(["type": 999]).title, "钻石明细", "未知类型要有兜底标题")
        XCTAssertEqual(record(["type": 2, "message": "自定义说明"]).title, "自定义说明",
                       "message 优先于类型文案")
    }

    func testEmptyRecordIsSafe() {
        let item = record([:])
        XCTAssertEqual(item.id, "")
        XCTAssertEqual(item.title, "钻石明细")
        XCTAssertEqual(item.amount, 0, accuracy: 0.001)
        XCTAssertEqual(item.amountText, "+0")
        XCTAssertEqual(item.time, "")
    }

    // MARK: - 月份导航

    func testMonthShiftAcrossYear() {
        XCTAssertEqual(BillMonthNavigator.shifted("2026-01", by: -1), "2025-12")
        XCTAssertEqual(BillMonthNavigator.shifted("2026-12", by: 1), "2027-01")
        XCTAssertEqual(BillMonthNavigator.shifted("2026-06", by: 0), "2026-06")
        XCTAssertEqual(BillMonthNavigator.shifted("bad", by: 1), "bad", "非法月份原样返回")
    }

    func testMonthDisplayAndBounds() {
        XCTAssertEqual(BillMonthNavigator.displayTitle("2026-12"), "2026年12月")
        XCTAssertEqual(BillMonthNavigator.displayTitle("2000-01"), "2000年1月")
        XCTAssertTrue(BillMonthNavigator.canGoBackward(from: "2026-12"))
        XCTAssertFalse(BillMonthNavigator.canGoBackward(from: "2000-01"),
                       "安卓时间选择器最早 2000-01")
    }

    func testCurrentMonthUsesInjectedTimeZone() {
        let zone = TimeZone(secondsFromGMT: 8 * 60 * 60) ?? .current
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23)) ?? Date()

        XCTAssertEqual(BillMonthNavigator.currentMonth(now: now, timeZone: zone), "2026-12")
        XCTAssertTrue(BillMonthNavigator.canGoForward(from: "2026-11", now: now, timeZone: zone))
        XCTAssertFalse(BillMonthNavigator.canGoForward(from: "2026-12", now: now, timeZone: zone))
        XCTAssertFalse(BillMonthNavigator.canGoForward(from: "2027-01", now: now, timeZone: zone))
    }
}
