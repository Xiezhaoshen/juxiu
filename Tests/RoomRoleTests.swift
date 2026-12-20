import XCTest
@testable import JuxiuLive

/// 房间权限矩阵的测试。
///
/// 这张表的值来自 Android 端散落各处的判断,我把它收敛成一处并锁死。
/// 改动任何一个权限都必须改测试 —— 这是刻意的摩擦,
/// 因为权限判断写错的后果是「普通观众能踢人」这种事故。
final class RoomPermissionsTests: XCTestCase {

    // MARK: - 角色映射

    func testRoleMappingFromUserIdentity() {
        XCTAssertEqual(RoomRole(userIdentity: 0), .host)
        XCTAssertEqual(RoomRole(userIdentity: 1), .admin)
        XCTAssertEqual(RoomRole(userIdentity: 2), .audience)
        XCTAssertEqual(RoomRole(userIdentity: 99), .audience, "未知身份一律按观众处理")
        XCTAssertEqual(RoomRole(userIdentity: nil), .audience)
    }

    func testRoleTitles() {
        XCTAssertEqual(RoomRole.host.title, "房主")
        XCTAssertEqual(RoomRole.admin.title, "管理")
        XCTAssertNil(RoomRole.audience.title, "普通观众不显示身份角标")
    }

    // MARK: - 房主权限

    func testHostPermissions() {
        let host = RoomPermissions(role: .host)

        XCTAssertTrue(host.canAuditApply)
        XCTAssertTrue(host.canLockSeat)
        XCTAssertTrue(host.canMuteOthers)
        XCTAssertTrue(host.canKick)
        XCTAssertTrue(host.canManageAdmins)
        XCTAssertTrue(host.canDissolveRoom)
    }

    func testHostCannotApplySeatOrSwipe() {
        let host = RoomPermissions(role: .host)

        XCTAssertFalse(host.canApplySeat, "房主本来就在麦上,不需要申请")
        XCTAssertFalse(host.canSwipeSwitchRoom, "房主正在播,不应滑走切房")
    }

    // MARK: - 管理权限

    func testAdminPermissions() {
        let admin = RoomPermissions(role: .admin)

        XCTAssertTrue(admin.canAuditApply)
        XCTAssertTrue(admin.canMuteOthers)
        XCTAssertTrue(admin.canKick)
    }

    func testAdminCannotLockSeatOrDissolve() {
        let admin = RoomPermissions(role: .admin)

        XCTAssertFalse(admin.canLockSeat, "封麦只给房主")
        XCTAssertFalse(admin.canDissolveRoom)
        XCTAssertFalse(admin.canManageAdmins, "管理不能任命其他管理,否则可以自我繁殖")
    }

    func testAdminCanSwipeAndApply() {
        let admin = RoomPermissions(role: .admin)

        XCTAssertTrue(admin.canSwipeSwitchRoom)
        XCTAssertTrue(admin.canApplySeat)
    }

    // MARK: - 观众权限

    func testAudienceHasNoManagementPowers() {
        let audience = RoomPermissions(role: .audience)

        XCTAssertFalse(audience.canAuditApply)
        XCTAssertFalse(audience.canLockSeat)
        XCTAssertFalse(audience.canMuteOthers)
        XCTAssertFalse(audience.canKick)
        XCTAssertFalse(audience.canManageAdmins)
        XCTAssertFalse(audience.canDissolveRoom)
    }

    func testAudienceCanSwipeAndApply() {
        let audience = RoomPermissions(role: .audience)

        XCTAssertTrue(audience.canSwipeSwitchRoom)
        XCTAssertTrue(audience.canApplySeat)
    }

    // MARK: - 长按菜单

    func testSeatActionsForAudienceOnlyHasProfile() {
        let actions = RoomPermissions(role: .audience).seatActions
        XCTAssertEqual(actions, [.viewProfile], "观众长按麦位只能看资料")
    }

    func testSeatActionsForHostIncludesAll() {
        let actions = RoomPermissions(role: .host).seatActions

        XCTAssertTrue(actions.contains(.toggleLock))
        XCTAssertTrue(actions.contains(.toggleMute))
        XCTAssertTrue(actions.contains(.kick))
        XCTAssertTrue(actions.contains(.toggleAdmin))
        XCTAssertTrue(actions.contains(.viewProfile))
    }

    func testSeatActionsForAdminExcludesLockAndAdminToggle() {
        let actions = RoomPermissions(role: .admin).seatActions

        XCTAssertFalse(actions.contains(.toggleLock), "封麦只给房主")
        XCTAssertFalse(actions.contains(.toggleAdmin))
        XCTAssertTrue(actions.contains(.toggleMute))
        XCTAssertTrue(actions.contains(.kick))
        XCTAssertTrue(actions.contains(.viewProfile))
    }

    // MARK: - 边界

    func testExplicitRoomOwnerFlagWins() {
        // 某些房型(拍卖房)会把房间所有权挂给非 0 号麦的人,
        // 这时要能显式指定,而不是只看 role
        let board = RoomPermissions(role: .admin, isRoomOwner: true)
        XCTAssertFalse(board.canSwipeSwitchRoom, "显式标记为房主时不应滑走")
    }
}

/// 上麦申请模型的测试
final class SeatApplicantTests: XCTestCase {

    func testParseApplicant() {
        let applicant = SeatApplicant(JSONObject([
            "userId": "u1",
            "nickname": "小明",
            "barleyNum": 3
        ]))

        XCTAssertEqual(applicant.userId, "u1")
        XCTAssertEqual(applicant.nickname, "小明")
        XCTAssertEqual(applicant.seatIndex, 3)
        XCTAssertEqual(applicant.seatText, "3 号麦")
    }

    func testApplicantWithoutSeatIndex() {
        let applicant = SeatApplicant(JSONObject(["userId": "u2"]))
        XCTAssertNil(applicant.seatIndex)
        XCTAssertEqual(applicant.seatText, "自动分配")
    }

    func testApplicantNicknameFallback() {
        let applicant = SeatApplicant(JSONObject(["userId": "u3"]))
        XCTAssertEqual(applicant.nickname, "用户", "缺昵称时应有兜底,不能显示空白")
    }
}
