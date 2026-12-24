import XCTest
@testable import JuxiuLive

/// 榜单规则 tab 与配置参数测试。
final class RankingRulesTests: XCTestCase {

    func testRuleTabs() {
        XCTAssertEqual(RankingRuleKind.allCases.map(\.rawValue),
                       ["wealthRank", "charmRank", "cycleRank", "unionRank"])
        XCTAssertEqual(RankingRuleKind.allCases.map(\.title),
                       ["财富榜", "魅力榜", "周星榜", "公会榜"])
    }

    func testRuleQueryParameters() {
        XCTAssertEqual(RankingRuleKind.wealth.parameters,
                       ["configGroup": "protocol", "configName": "wealthRank"])
        XCTAssertEqual(RankingRuleKind.union.parameters,
                       ["configGroup": "protocol", "configName": "unionRank"])
    }
}
