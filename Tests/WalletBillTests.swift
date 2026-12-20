import XCTest
@testable import JuxiuLive

/// 流水展示的测试。
///
/// 金额是用户最敏感的信息,格式化写错(符号反了、少一位、千分位错位)
/// 比「功能没做」更伤信任,所以这块必须有测试。
final class WalletBillTests: XCTestCase {

    private func bill(_ dict: [String: Any]) -> WalletBill {
        WalletBill(JSONObject(dict))
    }

    // MARK: - 方向

    func testIncomeByInOutFlag() {
        XCTAssertTrue(bill(["inOut": 1, "integralNum": 100]).isIncome)
        XCTAssertFalse(bill(["inOut": -1, "integralNum": 100]).isIncome,
                       "inOut = -1 是出账,即使金额是正数")
    }

    func testIncomeFallsBackToSignWhenFlagMissing() {
        XCTAssertTrue(bill(["integralNum": 100]).isIncome)
        XCTAssertFalse(bill(["integralNum": -100]).isIncome)
    }

    func testAmountIsAlwaysPositive() {
        // 展示符号由 isIncome 决定,amount 只给绝对值
        XCTAssertEqual(bill(["integralNum": -250]).amount, 250, accuracy: 0.001)
        XCTAssertEqual(bill(["integralNum": 250]).amount, 250, accuracy: 0.001)
    }

    // MARK: - 展示文本

    func testAmountTextSigns() {
        XCTAssertEqual(bill(["inOut": 1, "integralNum": 100]).amountText, "+100")
        XCTAssertEqual(bill(["inOut": -1, "integralNum": 100]).amountText, "-100")
    }

    func testAmountTextGrouping() {
        XCTAssertEqual(bill(["inOut": 1, "integralNum": 1200]).amountText, "+1,200")
        XCTAssertEqual(bill(["inOut": -1, "integralNum": 1234567]).amountText, "-123万",
                       "超过 1 万用「万」,且不带小数")
    }

    func testAmountTextWanWithDecimal() {
        XCTAssertEqual(bill(["inOut": 1, "integralNum": 12345]).amountText, "+1.2万")
    }

    func testAmountTextIntegerHasNoDecimalPoint() {
        XCTAssertEqual(bill(["integralNum": 99]).amountText, "+99")
        XCTAssertFalse(bill(["integralNum": 99]).amountText.contains("."))
    }

    // MARK: - 格式化函数

    func testFormatRules() {
        XCTAssertEqual(WalletBill.format(0), "0")
        XCTAssertEqual(WalletBill.format(999), "999")
        XCTAssertEqual(WalletBill.format(1000), "1,000")
        XCTAssertEqual(WalletBill.format(9999), "9,999")
        XCTAssertEqual(WalletBill.format(10000), "1万")
        XCTAssertEqual(WalletBill.format(15000), "1.5万")
        XCTAssertEqual(WalletBill.format(100.5), "100.50")
    }

    // MARK: - 其它字段

    func testTitleFallback() {
        XCTAssertEqual(bill([:]).title, "流水", "没有备注时不能显示空白标题")
        // 空字符串同样要兜底(原来这里误写成数组字面量 ["message"],编译不过)
        XCTAssertEqual(bill(["message": ""]).title, "流水")
        XCTAssertEqual(bill(["message": "送出玫瑰"]).title, "送出玫瑰")
    }

    func testStatusText() {
        XCTAssertEqual(bill(["orderStatus": 1]).statusText, "待支付")
        XCTAssertEqual(bill(["orderStatus": 2]).statusText, "已完成")
        XCTAssertNil(bill(["orderStatus": 99]).statusText, "未知状态不该瞎翻译")
        XCTAssertNil(bill([:]).statusText)
    }
}

/// 日期分组测试
final class BillSectionTests: XCTestCase {

    private func bill(_ time: String, _ amount: Double) -> WalletBill {
        WalletBill(JSONObject(["createTime": time, "integralNum": amount]))
    }

    func testGroupingByDate() {
        let sections = BillSection.group([
            bill("2026-12-20 11:00:00", 10),
            bill("2026-12-20 09:00:00", 20),
            bill("2026-12-19 22:00:00", 30)
        ])

        XCTAssertEqual(sections.count, 2)
        XCTAssertEqual(sections[0].date, "2026-12-20")
        XCTAssertEqual(sections[0].bills.count, 2, "同一天应合并")
        XCTAssertEqual(sections[1].date, "2026-12-19")
        XCTAssertEqual(sections[1].bills.count, 1)
    }

    func testGroupingPreservesServerOrder() {
        // 后端已经按时间倒序,分组后不能把顺序打乱
        let sections = BillSection.group([
            bill("2026-12-20 11:00:00", 1),
            bill("2026-12-19 11:00:00", 2),
            bill("2026-12-18 11:00:00", 3)
        ])

        XCTAssertEqual(sections.map(\.date), ["2026-12-20", "2026-12-19", "2026-12-18"])
    }

    func testBadTimeGoesToFallbackBucket() {
        XCTAssertEqual(BillSection.dateKey(from: "昨天"), "更早")
        XCTAssertEqual(BillSection.dateKey(from: ""), "更早")
        XCTAssertEqual(BillSection.dateKey(from: "2026-12-20 10:00:00"), "2026-12-20")
    }

    func testTimeOnlyPrefixIsUsed() {
        XCTAssertEqual(BillSection.dateKey(from: "2026-12-20T10:00:00Z"), "2026-12-20",
                       "ISO 格式也应能取到日期部分")
    }
}
