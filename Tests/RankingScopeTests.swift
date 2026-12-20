import XCTest
@testable import JuxiuLive

/// 排行榜维度枚举的测试。
///
/// 这两个枚举的 `rawValue` 直接被当作后端参数发出去,
/// 而页面又是用 `selectedSegmentIndex + 1` 反推的 ——
/// 一旦 rawValue 不连续,选中项就会错位。测试钉住这一点。
final class RankingScopeTests: XCTestCase {

    func testScopeRawValuesAreContiguous() {
        XCTAssertEqual(RankScope.allCases.map(\.rawValue), [1, 2, 3],
                       "页面用 selectedSegmentIndex + 1 反推,必须从 1 连续")
    }

    func testPeriodRawValuesAreContiguous() {
        XCTAssertEqual(RankPeriod.allCases.map(\.rawValue), [1, 2, 3, 4],
                       "同上")
    }

    func testScopeTitles() {
        XCTAssertEqual(RankScope.contribution.title, "贡献榜")
        XCTAssertEqual(RankScope.wealth.title, "财富榜")
        XCTAssertEqual(RankScope.charm.title, "魅力榜")
    }

    func testPeriodTitles() {
        XCTAssertEqual(RankPeriod.daily.title, "日榜")
        XCTAssertEqual(RankPeriod.weekly.title, "周榜")
        XCTAssertEqual(RankPeriod.monthly.title, "月榜")
        XCTAssertEqual(RankPeriod.total.title, "总榜")
    }

    func testIndexRoundTrip() {
        // 模拟 segmented 的选择 → 枚举 → segmented 的选择
        for (index, scope) in RankScope.allCases.enumerated() {
            XCTAssertEqual(RankScope(rawValue: index + 1), scope)
        }
        for (index, period) in RankPeriod.allCases.enumerated() {
            XCTAssertEqual(RankPeriod(rawValue: index + 1), period)
        }
    }

    func testInvalidRawValueReturnsNil() {
        XCTAssertNil(RankScope(rawValue: 0))
        XCTAssertNil(RankScope(rawValue: 99))
        XCTAssertNil(RankPeriod(rawValue: 0))
        XCTAssertNil(RankPeriod(rawValue: 5))
    }
}
