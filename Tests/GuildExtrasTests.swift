import XCTest
@testable import JuxiuLive

final class GuildExtrasTests: XCTestCase {

    func testIncomeParseAndFlatten() {
        let day1 = GuildIncomeDay(JSONObject([
            "dayDate": "2026-12-21",
            "incomeNum": 100.5,
            "detailList": [
                ["dayDate": "2026-12-21 10:00:00", "incomeNum": 60.5, "message": "礼物A"],
                ["dayDate": "2026-12-21 11:00:00", "incomeNum": 40, "message": "礼物B"]
            ]
        ]))
        let day2 = GuildIncomeDay(JSONObject([
            "dayDate": "2026-12-20",
            "incomeNum": 20,
            "detailList": []
        ]))

        XCTAssertEqual(day1.dayDate, "2026-12-21")
        XCTAssertEqual(day1.incomeNum, 100.5)
        XCTAssertEqual(day1.details.count, 2)
        XCTAssertEqual(day1.details.first?.message, "礼物A")

        let rows = GuildIncomeRow.flatten([day1, day2])
        XCTAssertEqual(rows.count, 4)
        XCTAssertEqual(rows[0], .day(day1))
        XCTAssertEqual(rows[1], .detail(day1.details[0]))
        XCTAssertEqual(rows[2], .detail(day1.details[1]))
        XCTAssertEqual(rows[3], .day(day2))
    }

    func testTypeAndDateRawValues() {
        XCTAssertEqual(GuildIncomeType.allCases.map(\.rawValue), [1, 2, 3, 4, 5])
        XCTAssertEqual(GuildIncomeDateType.allCases.map(\.rawValue), [1, 2, 3])
    }
}
