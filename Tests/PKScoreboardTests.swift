import XCTest
@testable import JuxiuLive

/// PK 计分板的测试。
///
/// 这些数字直接决定进度条怎么画、倒计时怎么跳,
/// 而 Android 端它们埋在 842 行的 `PKVideoLayout` 里,没有任何测试。
final class PKScoreboardTests: XCTestCase {

    private func makeBoard(left: Double, right: Double, endsIn: TimeInterval? = 300) -> PKScoreboard {
        PKScoreboard(
            left: .init(userId: "a", nickname: "主播A", avatar: nil, score: left),
            right: .init(userId: "b", nickname: "主播B", avatar: nil, score: right),
            endsAt: endsIn.map { Date().addingTimeInterval($0) },
            isPenaltyPhase: false,
            penaltyReason: nil
        )
    }

    // MARK: - 比例

    func testRatioWithBothZeroIsHalf() {
        let board = makeBoard(left: 0, right: 0)
        // 都为 0 时返回 0.5,否则进度条会卡在 0,看起来像坏了
        XCTAssertEqual(board.leftRatio, 0.5, accuracy: 0.001)
        XCTAssertEqual(board.rightRatio, 0.5, accuracy: 0.001)
    }

    func testRatioComputation() {
        let board = makeBoard(left: 300, right: 100)
        XCTAssertEqual(board.leftRatio, 0.75, accuracy: 0.001)
        XCTAssertEqual(board.rightRatio, 0.25, accuracy: 0.001)
    }

    func testRatioSumsToOne() {
        let board = makeBoard(left: 12345, right: 6789)
        XCTAssertEqual(board.leftRatio + board.rightRatio, 1.0, accuracy: 0.0001)
    }

    // MARK: - 胜负

    func testLeadingSide() {
        XCTAssertEqual(makeBoard(left: 100, right: 50).leadingSide?.userId, "a")
        XCTAssertEqual(makeBoard(left: 50, right: 100).leadingSide?.userId, "b")
        XCTAssertNil(makeBoard(left: 100, right: 100).leadingSide, "平分时没有领先方")
    }

    func testScoreGap() {
        XCTAssertEqual(makeBoard(left: 100, right: 40).scoreGap, 60, accuracy: 0.001)
    }

    // MARK: - 倒计时

    func testCountdownText() {
        let board = makeBoard(left: 0, right: 0, endsIn: 125)
        // 125 秒 → 02:05
        XCTAssertEqual(board.countdownText, "02:05")
    }

    func testExpiredCountdownIsZero() {
        let board = makeBoard(left: 0, right: 0, endsIn: -10)
        XCTAssertEqual(board.remainingSeconds, 0)
        XCTAssertFalse(board.isActive)
        XCTAssertEqual(board.countdownText, "00:00")
    }

    func testNoEndTimeIsInactive() {
        let board = makeBoard(left: 0, right: 0, endsIn: nil)
        XCTAssertFalse(board.isActive)
    }

    // MARK: - 更新

    func testApplyScoresUpdatesOnlyProvidedSide() {
        var board = makeBoard(left: 10, right: 20)
        board.applyScores(left: 99, right: nil)

        XCTAssertEqual(board.left.score, 99)
        XCTAssertEqual(board.right.score, 20, "未提供的分支不应被清零")
    }

    func testApplyScoresKeepsTiming() {
        var board = makeBoard(left: 0, right: 0, endsIn: 100)
        let before = board.remainingSeconds
        board.applyScores(left: 5, right: 5)

        // 分值更新不应该影响倒计时(时间以本地时钟为准)
        XCTAssertEqual(board.remainingSeconds, before)
    }

    // MARK: - 解析

    func testMakeFromRaw() {
        let raw = JSONObject([
            "userId": "anchor1",
            "nickname": "主播1",
            "pkNum": 500,
            "toUserId": "anchor2",
            "toNickname": "主播2",
            "toUserNum": 300,
            "pkStatus": 1
        ])

        let board = PKScoreboard.make(from: raw)
        XCTAssertNotNil(board)
        XCTAssertEqual(board?.left.userId, "anchor1")
        XCTAssertEqual(board?.right.userId, "anchor2")
        XCTAssertEqual(board?.left.score, 500)
        XCTAssertEqual(board?.right.score, 300)
        XCTAssertEqual(board?.isActive, true, "pkStatus=1 时应处于进行中")
    }

    func testMakeFromRawMissingUsersReturnsNil() {
        let raw = JSONObject(["pkNum": 100])
        XCTAssertNil(PKScoreboard.make(from: raw), "缺少双方用户时不应构造出计分板")
    }
}

/// 上麦状态机的测试。
final class SeatApplyStateTests: XCTestCase {

    func testCanApplyOnlyWhenIdleOrRejected() {
        XCTAssertTrue(SeatApplyState.idle.canApply)
        XCTAssertTrue(SeatApplyState.rejected.canApply)
        XCTAssertFalse(SeatApplyState.applying.canApply, "申请中重复点击会导致房主收到重复申请")
        XCTAssertFalse(SeatApplyState.onSeat(index: 3).canApply)
    }

    func testButtonTitles() {
        XCTAssertEqual(SeatApplyState.idle.buttonTitle, "申请上麦")
        XCTAssertEqual(SeatApplyState.applying.buttonTitle, "等待审批")
        XCTAssertEqual(SeatApplyState.rejected.buttonTitle, "重新申请")
        XCTAssertTrue(SeatApplyState.onSeat(index: 3).buttonTitle.contains("3"))
    }
}
