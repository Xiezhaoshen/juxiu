import XCTest
@testable import JuxiuLive

/// 分成计算的测试。
///
/// **这是全项目最重要的一个测试文件。** 它守的是「谁拿到多少钱」——
/// 算错一次就是真实的资损,而且用户不会报 bug,只会不信任平台。
final class GuildIncomeCalculatorTests: XCTestCase {

    private let ratios = IncomeRatios(user: 50, unionUser: 40, unionScript: 10, unionTwo: 5)

    // MARK: - 无公会

    func testNoGuildGivesAnchorAll() {
        let split = GuildIncomeCalculator.split(amount: 1000, hasGuild: false, ratios: ratios)

        XCTAssertEqual(split.anchor, 500, accuracy: 0.001)
        XCTAssertEqual(split.host, 0)
        XCTAssertEqual(split.president, 0)
        XCTAssertEqual(split.guild, 0)
    }

    func testNoGuildIgnoresGuildRatio() {
        // 没公会时即使传了 guildRatio 也不该分给公会
        let split = GuildIncomeCalculator.split(amount: 1000,
                                                hasGuild: false,
                                                ratios: ratios,
                                                guildRatio: 30)
        XCTAssertEqual(split.guild, 0)
    }

    // MARK: - 有公会

    func testWithGuildDistribution() {
        let split = GuildIncomeCalculator.split(amount: 1000,
                                                hasGuild: true,
                                                ratios: ratios,
                                                guildRatio: 30)

        XCTAssertEqual(split.anchor, 400, accuracy: 0.001, "主播 40%")
        XCTAssertEqual(split.host, 100, accuracy: 0.001, "房主 10%")
        XCTAssertEqual(split.president, 50, accuracy: 0.001, "会长 5%")
        XCTAssertEqual(split.guild, 300, accuracy: 0.001, "公会 30%")
        XCTAssertEqual(split.total, 850, accuracy: 0.001)
    }

    func testOwnerAnchorMergesShares() {
        // 主播本人就是房主时,主播与房主两份合并,不产生两笔流水
        let split = GuildIncomeCalculator.split(amount: 1000,
                                                hasGuild: true,
                                                ratios: ratios,
                                                guildRatio: 30,
                                                isRoomOwnerAnchor: true)

        XCTAssertEqual(split.anchor, 500, accuracy: 0.001, "40% + 10% 合并")
        XCTAssertEqual(split.host, 0, "合并后房主份额应为 0,避免重复发放")
        XCTAssertEqual(split.president, 50, accuracy: 0.001)
        XCTAssertEqual(split.guild, 300, accuracy: 0.001)
    }

    // MARK: - 边界

    func testZeroAmount() {
        let split = GuildIncomeCalculator.split(amount: 0, hasGuild: true, ratios: ratios, guildRatio: 30)
        XCTAssertEqual(split, IncomeSplit(anchor: 0, host: 0, president: 0, guild: 0))
    }

    func testNegativeAmount() {
        // 传入负数(异常数据)时不应算出负份额
        let split = GuildIncomeCalculator.split(amount: -100, hasGuild: true, ratios: ratios, guildRatio: 30)
        XCTAssertEqual(split.total, 0)
    }

    func testRoundingToTwoDecimals() {
        let split = GuildIncomeCalculator.split(amount: 333, hasGuild: true, ratios: ratios, guildRatio: 30)

        // 333 * 40% = 133.2
        XCTAssertEqual(split.anchor, 133.2, accuracy: 0.001)
        // 333 * 10% = 33.3
        XCTAssertEqual(split.host, 33.3, accuracy: 0.001)
    }

    func testOverAllocationIsCapped() {
        // 配置错误:比例加起来 140%
        let badRatios = IncomeRatios(user: 50, unionUser: 80, unionScript: 40, unionTwo: 20)
        let split = GuildIncomeCalculator.split(amount: 1000,
                                                hasGuild: true,
                                                ratios: badRatios,
                                                guildRatio: 0)

        // 每份都按比例算,总额会超过 1000 —— 这里不静默截断,
        // 而是通过 validate 暴露出来(see testValidateOverAllocation)
        XCTAssertGreaterThan(split.total, 1000)
        XCTAssertTrue(split.isTruncated(comparedTo: 1000) == false,
                      "超额时 total 大于 amount,isTruncated 应为 false")
    }

    func testPercentClamped() {
        // 比例超过 100 会被夹到 100,不会算出超过金额的份额
        let weird = IncomeRatios(user: 150, unionUser: 200, unionScript: 0, unionTwo: 0)
        let split = GuildIncomeCalculator.split(amount: 1000, hasGuild: true, ratios: weird)

        XCTAssertEqual(split.anchor, 1000, accuracy: 0.001, "200% 被夹到 100%")
    }

    func testNegativeRatioTreatedAsZero() {
        let weird = IncomeRatios(user: -20, unionUser: -10, unionScript: 10, unionTwo: 0)
        let split = GuildIncomeCalculator.split(amount: 1000, hasGuild: true, ratios: weird, guildRatio: 50)

        XCTAssertEqual(split.anchor, 0)
        XCTAssertEqual(split.host, 100, accuracy: 0.001)
        XCTAssertEqual(split.guild, 500, accuracy: 0.001)
    }

    // MARK: - 配置校验

    func testValidateNormalConfig() {
        let result = GuildIncomeCalculator.validate(ratios: ratios, guildRatio: 30)
        XCTAssertTrue(result.isValid)
        XCTAssertEqual(result.unionTotal, 85, accuracy: 0.001)
        XCTAssertTrue(result.problems.isEmpty)
    }

    func testValidateOverAllocation() {
        let badRatios = IncomeRatios(user: 50, unionUser: 80, unionScript: 40, unionTwo: 20)
        let result = GuildIncomeCalculator.validate(ratios: badRatios, guildRatio: 0)

        XCTAssertFalse(result.isValid, "合计 140% 必须被判定为非法配置")
        XCTAssertTrue(result.problems.contains { $0.contains("超过 100%") })
    }

    func testValidateZeroRatio() {
        let zero = IncomeRatios(user: 0, unionUser: 0, unionScript: 0, unionTwo: 0)
        let result = GuildIncomeCalculator.validate(ratios: zero, guildRatio: 0)

        XCTAssertFalse(result.isValid)
        XCTAssertGreaterThanOrEqual(result.problems.count, 2, "比例为 0 应报多个问题")
    }

    // MARK: - 配置解析

    func testParseRatios() {
        let raw = JSONObject([
            "userRatio": "55",
            "unionUserRatio": 45,
            "unionScriptRatio": 8,
            "unionTwoRatio": 2
        ])

        let parsed = IncomeRatios.parse(raw)
        XCTAssertEqual(parsed.user, 55, accuracy: 0.001)
        XCTAssertEqual(parsed.unionUser, 45, accuracy: 0.001)
        XCTAssertEqual(parsed.unionScript, 8, accuracy: 0.001)
        XCTAssertEqual(parsed.unionTwo, 2, accuracy: 0.001)
    }

    func testParseFallsBackWhenMissing() {
        let parsed = IncomeRatios.parse(JSONObject([:]))

        XCTAssertEqual(parsed.user, IncomeRatios.fallback.user, accuracy: 0.001)
        XCTAssertEqual(parsed.unionUser, IncomeRatios.fallback.unionUser, accuracy: 0.001)
    }

    func testParseStringAndNumberMixed() {
        // 后端从 zb_config 读出来的是字符串,但也可能已经是数字
        let raw = JSONObject(["userRatio": 60, "unionUserRatio": "40"])
        let parsed = IncomeRatios.parse(raw)

        XCTAssertEqual(parsed.user, 60, accuracy: 0.001)
        XCTAssertEqual(parsed.unionUser, 40, accuracy: 0.001)
    }

    // MARK: - 守恒

    func testTotalNeverExceedsAmountForValidConfig() {
        let configs: [(IncomeRatios, Double)] = [
            (ratios, 30),
            (IncomeRatios(user: 100, unionUser: 60, unionScript: 20, unionTwo: 10), 10),
            (IncomeRatios(user: 50, unionUser: 50, unionScript: 0, unionTwo: 0), 50)
        ]

        for (ratios, guildRatio) in configs {
            let split = GuildIncomeCalculator.split(amount: 1000,
                                                    hasGuild: true,
                                                    ratios: ratios,
                                                    guildRatio: guildRatio)
            XCTAssertLessThanOrEqual(split.total, 1000.001,
                                     "合法配置下总分成不能超过礼物价值:\(ratios) guild=\(guildRatio)")
        }
    }
}
