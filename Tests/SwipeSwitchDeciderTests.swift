import XCTest
@testable import JuxiuLive

/// 上下滑切房的判定测试。
///
/// Android 用 `GestureDetector.onFling`(位移 160 / 速度 900),
/// iOS 的 pan 手势两者都给,所以判定要同时考虑 —— 只判位移会让
/// 「快速轻扫」失效,而那正是用户最常用的手势。
final class SwipeSwitchDeciderTests: XCTestCase {

    // MARK: - 阈值

    func testSmallMovementDoesNothing() {
        let direction = SwipeSwitchDecider.decide(
            translationY: -50, velocityY: -300,
            hasPrevious: true, hasNext: true
        )
        XCTAssertEqual(direction, .none, "轻微滑动应视为误触")
    }

    func testDragBeyondThresholdGoesNext() {
        let direction = SwipeSwitchDecider.decide(
            translationY: -200, velocityY: -100,
            hasPrevious: true, hasNext: true
        )
        XCTAssertEqual(direction, .next, "上滑且位移够 → 下一个房间")
    }

    func testDragDownBeyondThresholdGoesPrevious() {
        let direction = SwipeSwitchDecider.decide(
            translationY: 200, velocityY: 100,
            hasPrevious: true, hasNext: true
        )
        XCTAssertEqual(direction, .previous)
    }

    // MARK: - 快速轻扫

    func testFlingWithoutEnoughTranslation() {
        // 位移很远不够但速度很快 —— iOS 上这是常见手势,必须能触发
        let direction = SwipeSwitchDecider.decide(
            translationY: -40, velocityY: -1500,
            hasPrevious: true, hasNext: true
        )
        XCTAssertEqual(direction, .next, "速度达标即应触发,不要求位移")
    }

    // MARK: - 边界

    func testNoNextRoomReturnsNone() {
        let direction = SwipeSwitchDecider.decide(
            translationY: -300, velocityY: -2000,
            hasPrevious: true, hasNext: false
        )
        XCTAssertEqual(direction, .none, "已经是最后一个房间,不该给非法的前进")
    }

    func testNoPreviousRoomReturnsNone() {
        let direction = SwipeSwitchDecider.decide(
            translationY: 300, velocityY: 2000,
            hasPrevious: false, hasNext: true
        )
        XCTAssertEqual(direction, .none)
    }

    // MARK: - 房主

    func testHostCannotSwipe() {
        // 对应 Android `switchRoomBySwipe` 里的 userIdentity == 0 判断
        let direction = SwipeSwitchDecider.decide(
            translationY: -500, velocityY: -3000,
            hasPrevious: true, hasNext: true,
            canSwipe: false
        )
        XCTAssertEqual(direction, .none, "房主正在播,不应滑走")
    }

    // MARK: - 目标下标

    func testTargetIndexNext() {
        XCTAssertEqual(SwipeSwitchDecider.targetIndex(current: 1, direction: .next, total: 5), 2)
    }

    func testTargetIndexPrevious() {
        XCTAssertEqual(SwipeSwitchDecider.targetIndex(current: 2, direction: .previous, total: 5), 1)
    }

    func testTargetIndexAtBounds() {
        XCTAssertNil(SwipeSwitchDecider.targetIndex(current: 0, direction: .previous, total: 5))
        XCTAssertNil(SwipeSwitchDecider.targetIndex(current: 4, direction: .next, total: 5))
    }

    func testTargetIndexNone() {
        XCTAssertNil(SwipeSwitchDecider.targetIndex(current: 2, direction: .none, total: 5))
    }

    func testTargetIndexEmptyList() {
        XCTAssertNil(SwipeSwitchDecider.targetIndex(current: 0, direction: .next, total: 0))
    }
}
