import XCTest
@testable import JuxiuLive

/// 等级进度的测试。
///
/// 「还差多少升级」算错会让用户觉得平台在黑他的数据,所以边界必须焊死:
/// 低于首档、正好卡在门槛上、满级、空表、乱序、重复门槛。
final class LevelProgressTests: XCTestCase {

    private func tier(_ level: Int, _ threshold: Double) -> LevelTier {
        LevelTier(JSONObject(["grade": level, "name": "Lv.\(level)", "integralNum": threshold]))
    }

    private var sample: [LevelTier] {
        [tier(1, 0), tier(2, 100), tier(3, 500), tier(4, 2000)]
    }

    // MARK: - 当前档位

    func testCurrentTierAtZero() {
        let progress = LevelProgress(tiers: sample, currentValue: 0)
        XCTAssertEqual(progress.currentTier?.level, 1)
    }

    func testCurrentTierBelowFirstThresholdStillShowsFirst() {
        // 门槛表如果从 100 起,新用户(0)也应该看到第一档,而不是空白
        let progress = LevelProgress(tiers: [tier(1, 100), tier(2, 500)], currentValue: 0)
        XCTAssertEqual(progress.currentTier?.level, 1)
    }

    func testCurrentTierExactThreshold() {
        let progress = LevelProgress(tiers: sample, currentValue: 500)
        XCTAssertEqual(progress.currentTier?.level, 3, "正好达到门槛就算升档")
    }

    func testCurrentTierBetweenThresholds() {
        let progress = LevelProgress(tiers: sample, currentValue: 499)
        XCTAssertEqual(progress.currentTier?.level, 2)
    }

    func testCurrentTierAboveMax() {
        let progress = LevelProgress(tiers: sample, currentValue: 99_999)
        XCTAssertEqual(progress.currentTier?.level, 4)
        XCTAssertTrue(progress.isMaxLevel)
    }

    // MARK: - 下一档

    func testNextTier() {
        let progress = LevelProgress(tiers: sample, currentValue: 100)
        XCTAssertEqual(progress.nextTier?.level, 3)
    }

    func testNextTierNilAtMax() {
        let progress = LevelProgress(tiers: sample, currentValue: 2000)
        XCTAssertNil(progress.nextTier)
    }

    // MARK: - 进度比例

    func testProgressRatioMidway() {
        // 100 → 500 之间,当前 300 = 50%
        let progress = LevelProgress(tiers: sample, currentValue: 300)
        XCTAssertEqual(progress.progressRatio, 0.5, accuracy: 0.001)
    }

    func testProgressRatioAtThresholdIsZero() {
        let progress = LevelProgress(tiers: sample, currentValue: 100)
        XCTAssertEqual(progress.progressRatio, 0, accuracy: 0.001,
                       "刚升级时应该是 0%,不是 100%")
    }

    func testProgressRatioAtMaxIsFull() {
        let progress = LevelProgress(tiers: sample, currentValue: 5000)
        XCTAssertEqual(progress.progressRatio, 1, accuracy: 0.001)
    }

    func testProgressRatioClamped() {
        let progress = LevelProgress(tiers: sample, currentValue: 1999)
        XCTAssertGreaterThanOrEqual(progress.progressRatio, 0)
        XCTAssertLessThanOrEqual(progress.progressRatio, 1)
    }

    func testProgressRatioEmptyTiers() {
        let progress = LevelProgress(tiers: [], currentValue: 100)
        XCTAssertEqual(progress.progressRatio, 0)
        XCTAssertNil(progress.currentTier)
    }

    // MARK: - 剩余

    func testRemaining() {
        let progress = LevelProgress(tiers: sample, currentValue: 300)
        XCTAssertEqual(progress.remaining, 200, accuracy: 0.001)
    }

    func testRemainingAtMaxIsZero() {
        let progress = LevelProgress(tiers: sample, currentValue: 9999)
        XCTAssertEqual(progress.remaining, 0)
    }

    func testRemainingNeverNegative() {
        let progress = LevelProgress(tiers: sample, currentValue: 1999)
        XCTAssertGreaterThanOrEqual(progress.remaining, 0)
    }

    // MARK: - 乱序与重复

    func testUnsortedTiersAreSorted() {
        let shuffled = [tier(3, 500), tier(1, 0), tier(4, 2000), tier(2, 100)]
        let progress = LevelProgress(tiers: shuffled, currentValue: 250)

        XCTAssertEqual(progress.tiers.map(\.level), [1, 2, 3, 4], "必须按门槛排序")
        XCTAssertEqual(progress.currentTier?.level, 2)
    }

    func testDuplicateThresholdsAreDeduped() {
        let duplicated = [tier(1, 0), tier(2, 100), tier(3, 100), tier(4, 500)]
        let progress = LevelProgress(tiers: duplicated, currentValue: 150)

        XCTAssertEqual(progress.tiers.count, 3, "重复门槛只保留一个")
        XCTAssertEqual(progress.tiers.last?.threshold, 500)
    }

    // MARK: - 负值

    func testNegativeValueTreatedAsZero() {
        let progress = LevelProgress(tiers: sample, currentValue: -50)
        XCTAssertEqual(progress.currentTier?.level, 1)
        XCTAssertGreaterThanOrEqual(progress.progressRatio, 0)
    }

    // MARK: - 文案

    func testProgressText() {
        let progress = LevelProgress(tiers: sample, currentValue: 300)
        XCTAssertTrue(progress.progressText.contains("200"))
    }

    func testProgressTextAtMax() {
        let progress = LevelProgress(tiers: sample, currentValue: 99_999)
        XCTAssertEqual(progress.progressText, "已达最高等级")
    }

    func testFormat() {
        XCTAssertEqual(LevelProgress.format(0), "0")
        XCTAssertEqual(LevelProgress.format(999), "999")
        XCTAssertEqual(LevelProgress.format(10_000), "1万")
        XCTAssertEqual(LevelProgress.format(15_000), "1.5万")
        XCTAssertEqual(LevelProgress.format(12.5), "12.5")
    }
}

/// 等级档位解析测试
final class LevelTierTests: XCTestCase {

    func testParsing() {
        let tier = LevelTier(JSONObject([
            "grade": 5,
            "name": "黄金",
            "icon": "https://a.com/i.png",
            "integralNum": 1200
        ]))

        XCTAssertEqual(tier.level, 5)
        XCTAssertEqual(tier.name, "黄金")
        XCTAssertEqual(tier.icon, "https://a.com/i.png")
        XCTAssertEqual(tier.threshold, 1200, accuracy: 0.001)
    }

    func testFallbacks() {
        let tier = LevelTier(JSONObject(["level": 2]))
        XCTAssertEqual(tier.level, 2)
        XCTAssertEqual(tier.name, "Lv.2", "缺名字时应显示等级序号")
        XCTAssertEqual(tier.threshold, 0, accuracy: 0.001)
    }
}
