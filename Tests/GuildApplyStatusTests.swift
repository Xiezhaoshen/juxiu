import XCTest
@testable import JuxiuLive

/// 公会审核状态展示的测试。
///
/// 这部分逻辑决定「用户在申请页看到什么」,而审核状态是异步变化的
/// (人工审核,可能几天),所以每个分支都必须说得清楚 ——
/// 说错会让用户以为申请丢了。
final class GuildApplyStatusTests: XCTestCase {

    private func guild(_ dict: [String: Any]) -> Guild {
        Guild(JSONObject(dict))
    }

    // MARK: - 状态文案

    func testStatusTexts() {
        XCTAssertEqual(guild(["status": 0]).applyStatusText, "审核中")
        XCTAssertEqual(guild(["status": 1]).applyStatusText, "审核通过")
        XCTAssertEqual(guild(["status": 2]).applyStatusText, "审核未通过")
        XCTAssertEqual(guild([:]).applyStatusText, "未提交申请")
    }

    // MARK: - 说明文案

    func testDetailMentionsManualReview() {
        XCTAssertTrue(guild(["status": 0]).applyStatusDetail.contains("审核"))
    }

    func testApprovedDetailMentionsInvite() {
        XCTAssertTrue(guild(["status": 1]).applyStatusDetail.contains("邀请"))
    }

    func testRejectedUsesRefusalCause() {
        let rejected = guild(["status": 2, "refusalCause": "公会名称不合规"])
        XCTAssertEqual(rejected.applyStatusDetail, "公会名称不合规",
                       "有拒绝原因时应直接展示,而不是泛泛的「未通过」")
    }

    func testRejectedWithoutCause() {
        let rejected = guild(["status": 2])
        XCTAssertTrue(rejected.applyStatusDetail.contains("重新提交"))
    }

    // MARK: - 拒绝原因字段

    func testRefusalCauseVariants() {
        XCTAssertEqual(guild(["refusalCause": "原因A"]).refusalCause, "原因A")
        XCTAssertEqual(guild(["refusal_cause": "原因B"]).refusalCause, "原因B")
        XCTAssertNil(guild(["refusalCause": "   "]).refusalCause, "空白应视为没有原因")
        XCTAssertNil(guild([:]).refusalCause)
    }

    // MARK: - 能否重新提交

    func testCanReapply() {
        XCTAssertTrue(guild(["status": 2]).canReapply, "被拒后可以改资料重提")
        XCTAssertTrue(guild([:]).canReapply, "没申请过当然可以申请")
        XCTAssertFalse(guild(["status": 0]).canReapply, "审核中不能重复提交")
        XCTAssertFalse(guild(["status": 1]).canReapply, "已通过不需要再申请")
    }

    // MARK: - 与状态枚举一致

    func testStatusEnumAlignment() {
        // applyStatusText 依赖 Status 枚举,这里确认映射不错位
        XCTAssertEqual(guild(["status": 0]).status, .reviewing)
        XCTAssertEqual(guild(["status": 1]).status, .approved)
        XCTAssertEqual(guild(["status": 2]).status, .rejected)
        XCTAssertEqual(guild([:]).status, .none)
    }
}
