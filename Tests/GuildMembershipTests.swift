import XCTest
@testable import JuxiuLive

/// 公会成员关系字段的回归测试。
///
/// 旧实现把 `isJoin`(后端字段:「是否允许申请加入」)当成「我已入会」,
/// 会导致列表/详情错误显示「已在本公会」或隐藏申请入口。
final class GuildMembershipTests: XCTestCase {

    func testIsJoinIsPermissionNotMembership() {
        let openButNotJoined = Guild(JSONObject([
            "isJoin": 1,
            "userStatus": 0
        ]))
        XCTAssertTrue(openButNotJoined.isJoinAllowed)
        XCTAssertFalse(openButNotJoined.isJoined, "允许加入不等于已经加入")

        let closedButJoined = Guild(JSONObject([
            "isJoin": 0,
            "userStatus": 2
        ]))
        XCTAssertFalse(closedButJoined.isJoinAllowed)
        XCTAssertTrue(closedButJoined.isJoined, "已加入后关闭申请入口,仍应算成员")
    }

    func testUserStatusMapping() {
        XCTAssertFalse(Guild(JSONObject(["userStatus": 0])).isJoined)
        XCTAssertFalse(Guild(JSONObject(["userStatus": 1])).isJoined, "申请中不算已加入")
        XCTAssertTrue(Guild(JSONObject(["userStatus": 2])).isJoined)
        XCTAssertFalse(Guild(JSONObject([:])).isJoined, "缺字段时不能误判为已加入")
    }

    func testJoinHint() {
        XCTAssertEqual(Guild(JSONObject(["userStatus": 2])).joinHint, "已在本公会")
        XCTAssertEqual(Guild(JSONObject(["isJoin": 0, "userStatus": 0])).joinHint, "当前暂不允许加入")
        XCTAssertEqual(Guild(JSONObject(["isJoin": 1, "userStatus": 0])).joinHint, "加入公会后可开播")
    }
}
