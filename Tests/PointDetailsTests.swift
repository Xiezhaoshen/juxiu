import XCTest
@testable import JuxiuLive

/// 积分明细:接口参数 / 模型解析。
final class PointDetailsTests: XCTestCase {

    func testEndpointPath() {
        XCTAssertEqual(API.PointDetails.list, "bill/pointBill/list")
    }

    func testQueryParametersForAllTabs() {
        let all = PointDetailsService.parameters(kind: .all, page: 1)
        XCTAssertEqual(all["pageNum"], "1")
        XCTAssertEqual(all["pageSize"], "10")
        XCTAssertNil(all["inOut"], "全部 Tab 不能传 inOut,否则会被后端过滤成单一方向")

        let income = PointDetailsService.parameters(kind: .income, page: 2, pageSize: 20)
        XCTAssertEqual(income["inOut"], "1")
        XCTAssertEqual(income["pageNum"], "2")
        XCTAssertEqual(income["pageSize"], "20")

        let expense = PointDetailsService.parameters(kind: .expense, page: 1)
        XCTAssertEqual(expense["inOut"], "-1")
    }

    func testTabTitlesMatchAndroid() {
        XCTAssertEqual(PointBillKind.allCases.map { $0.title }, ["全部", "收入记录", "支出记录"])
        XCTAssertNil(PointBillKind.all.inOut)
    }

    func testParseIncomeAndExpenseRows() {
        let income = PointBillItem(JSONObject([
            "id": "b1",
            "inOut": 1,
            "integralNum": "1200",
            "message": "签到奖励",
            "createTime": "2026-12-20 11:30:00"
        ]))
        XCTAssertTrue(income.isIncome)
        XCTAssertEqual(income.amountText, "+1,200")
        XCTAssertEqual(income.summary, "签到奖励")
        XCTAssertEqual(income.displayTime, "2026-12-20 11:30:00")

        let expense = PointBillItem(JSONObject([
            "id": "b2",
            "inOut": -1,
            "integralNum": 50,
            "message": "购买装扮"
        ]))
        XCTAssertFalse(expense.isIncome)
        XCTAssertEqual(expense.amountText, "-50", "支出方向由 inOut 决定,不依赖金额正负号")
    }

    func testEmptyMessageFallsBack() {
        let item = PointBillItem(JSONObject(["inOut": 1, "integralNum": 1]))
        XCTAssertEqual(item.summary, "积分变动")
        XCTAssertEqual(item.displayTime, "")
    }
}
