import XCTest
@testable import JuxiuLive

/// 注销状态与规则测试。
///
/// 这里的规则必须与后端 `RestUserController.cancelApply` 完全一致:
/// ```java
/// if (apply != null && apply.getStatus() != 1) return fail("请勿重复申请");
/// ```
/// 客户端如果不按同样规则控制按钮,用户会看到可点的「申请注销」但每次都被拒,
/// 而且错误提示还是自己的 toast,很难判断到底哪一步错了。
final class AccountDeletionTests: XCTestCase {

    private func status(_ dict: [String: Any]) -> AccountDeletionStatus {
        AccountDeletionStatus(JSONObject(dict))
    }

    // MARK: - 阶段映射

    func testPhaseMapping() {
        XCTAssertEqual(status([:]).phase, .none, "没有 status 视为未申请")
        XCTAssertEqual(status(["status": 0]).phase, .pending)
        XCTAssertEqual(status(["status": 1]).phase, .rejected)
        XCTAssertEqual(status(["status": 2]).phase, .approved)
        XCTAssertEqual(status(["status": 99]).phase, .none, "未知状态按未申请处理更安全")
    }

    // MARK: - 能否申请

    func testCanApplyOnlyWhenNoneOrRejected() {
        XCTAssertTrue(status([:]).canApply, "从未申请 → 可以申请")
        XCTAssertTrue(status(["status": 1]).canApply, "上次未通过 → 可以重新申请")
        XCTAssertFalse(status(["status": 0]).canApply, "审核中不能再申请(后端会拒)")
        XCTAssertFalse(status(["status": 2]).canApply, "已通过,不能再申请")
    }

    // MARK: - 撤销

    func testCannotWithdraw() {
        // 后端没有撤销接口,客户端不能假装有这个能力
        XCTAssertFalse(status(["status": 0]).canWithdraw)
        XCTAssertFalse(status([:]).canWithdraw)
    }

    // MARK: - 文案

    func testTitles() {
        XCTAssertEqual(status([:]).title, "未申请注销")
        XCTAssertEqual(status(["status": 0]).title, "注销申请审核中")
        XCTAssertEqual(status(["status": 1]).title, "上次注销申请未通过")
        XCTAssertEqual(status(["status": 2]).title, "注销申请已通过")
    }

    func testRejectedDetailUsesAuditOpinion() {
        let rejected = status(["status": 1, "auditOpinion": "存在未完成的提现"])
        XCTAssertTrue(rejected.detail.contains("存在未完成的提现"),
                      "有审核意见时应展示给用户")
    }

    func testRejectedDetailWithoutOpinion() {
        let rejected = status(["status": 1])
        XCTAssertTrue(rejected.detail.contains("重新提交"))
    }

    func testPendingDetailMentionsCustomerService() {
        // 不能撤销,只能引导联系客服
        XCTAssertTrue(status(["status": 0]).detail.contains("客服"))
    }

    // MARK: - 原因展示

    func testReasonTextCombinations() {
        XCTAssertNil(status([:]).reasonText)
        XCTAssertEqual(status(["cancelName": "不想用了"]).reasonText, "不想用了")
        XCTAssertEqual(status(["reason": "太吵"]).reasonText, "太吵")
        XCTAssertEqual(status(["cancelName": "其他", "reason": "太吵"]).reasonText, "其他:太吵")
    }

    // MARK: - 原因列表

    func testCancelReasonParsing() {
        let reason = CancelReason(JSONObject(["id": "c1", "cancelName": "不想用了"]))
        XCTAssertEqual(reason.id, "c1")
        XCTAssertEqual(reason.name, "不想用了")
    }

    func testCancelReasonFallback() {
        let reason = CancelReason(JSONObject([:]))
        XCTAssertEqual(reason.name, "其他", "缺名称时应有兜底,不能显示空白选项")
        XCTAssertEqual(reason.id, "")
    }
}
