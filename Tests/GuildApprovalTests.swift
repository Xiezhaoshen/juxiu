import XCTest
@testable import JuxiuLive

/// 公会审批编码的测试。
///
/// 后端只接受 **1 同意 / 2 拒绝**。写成 0/1 会让「同意」变成「拒绝」,
/// 而且接口可能返回成功 —— 表现为「点了同意但人被拒了」,
/// 这种 bug 靠人工点很难发现,只能靠测试钉住。
final class GuildApprovalTests: XCTestCase {

    func testRawValues() {
        XCTAssertEqual(GuildApproval.approve.rawValue, 1)
        XCTAssertEqual(GuildApproval.reject.rawValue, 2)
    }

    func testTitles() {
        XCTAssertEqual(GuildApproval.approve.title, "同意")
        XCTAssertEqual(GuildApproval.reject.title, "拒绝")
    }

    func testOnlyRejectRequiresReason() {
        XCTAssertFalse(GuildApproval.approve.requiresReason)
        XCTAssertTrue(GuildApproval.reject.requiresReason,
                      "拒绝必须给理由,否则公会和主播之间容易产生矛盾")
    }

    func testManageTabsHaveCorrectPaths() {
        XCTAssertEqual(GuildManageTab.members.path, API.Guild.members)
        XCTAssertEqual(GuildManageTab.joinRequests.path, API.Guild.joinRequests)
        XCTAssertEqual(GuildManageTab.exitRequests.path, API.Guild.exitRequests)
    }

    func testMembersTabHasNoApprovalPath() {
        XCTAssertNil(GuildManageTab.members.handlePath, "成员列表没有审批动作")
        XCTAssertEqual(GuildManageTab.joinRequests.handlePath, API.Guild.handleJoin)
        XCTAssertEqual(GuildManageTab.exitRequests.handlePath, API.Guild.handleExit)
    }

    func testTabIndexMapping() {
        // segmented 的 index 直接映射 rawValue,顺序不能变
        XCTAssertEqual(GuildManageTab.allCases.map(\.rawValue), [0, 1, 2])
    }
}

/// 公会申请模型测试
final class GuildApplicationTests: XCTestCase {

    private func application(_ dict: [String: Any]) -> GuildApplication {
        GuildApplication(JSONObject(dict))
    }

    func testParsing() {
        let item = application([
            "id": "a1",
            "userId": "u1",
            "nickname": "小明",
            "reason": "想加入",
            "createTime": "2026-12-20 10:00:00"
        ])

        XCTAssertEqual(item.id, "a1")
        XCTAssertEqual(item.userId, "u1")
        XCTAssertEqual(item.nickname, "小明")
        XCTAssertEqual(item.reason, "想加入")
        XCTAssertEqual(item.applyTime, "2026-12-20 10:00:00")
    }

    func testNicknameFallback() {
        XCTAssertEqual(application([:]).nickname, "用户")
    }

    func testRoleFromIdentity() {
        XCTAssertEqual(application(["userIdentity": 0]).role, .president)
        XCTAssertEqual(application(["userIdentity": 1]).role, .admin)
        XCTAssertEqual(application([:]).role, .member)
    }
}

/// 公会管理权限的测试
final class GuildManagePermissionTests: XCTestCase {

    private func guild(_ dict: [String: Any]) -> Guild {
        Guild(JSONObject(dict))
    }

    func testPresidentCanManage() {
        XCTAssertTrue(guild(["userIdentity": 0]).canManage)
    }

    func testAdminCanManage() {
        XCTAssertTrue(guild(["userIdentity": 1]).canManage)
    }

    func testMemberCannotManage() {
        XCTAssertFalse(guild(["userIdentity": 2]).canManage)
        XCTAssertFalse(guild([:]).canManage, "没有身份信息时按无权限处理")
    }
}
