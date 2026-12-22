import XCTest
@testable import JuxiuLive

final class RegisterAndGuildTests: XCTestCase {

    func testRegisterValidatorAcceptsValidForm() {
        XCTAssertNil(RegisterFormValidator.validate(mobile: "13800138000",
                                                    code: "123456",
                                                    password: "123456",
                                                    agreed: true))
    }

    func testRegisterValidatorRejectsInvalidForm() {
        XCTAssertNotNil(RegisterFormValidator.validate(mobile: "1380013800",
                                                       code: "123456",
                                                       password: "123456",
                                                       agreed: true))
        XCTAssertNotNil(RegisterFormValidator.validate(mobile: "13800138000",
                                                       code: "",
                                                       password: "123456",
                                                       agreed: true))
        XCTAssertNotNil(RegisterFormValidator.validate(mobile: "13800138000",
                                                       code: "123456",
                                                       password: "123",
                                                       agreed: true))
        XCTAssertNotNil(RegisterFormValidator.validate(mobile: "13800138000",
                                                       code: "123456",
                                                       password: "123456",
                                                       agreed: false))
    }

    func testRegisterAndGuildPaths() {
        XCTAssertEqual(API.Account.register, "user/register")
        XCTAssertEqual(API.Guild.updateIntro, "union/union/setIntro")
        XCTAssertEqual(API.Guild.setAvatar, "union/union/setAvatar")
        XCTAssertEqual(API.Guild.setIsJoin, "union/union/setIsJoin")
        XCTAssertEqual(API.Guild.removeMember, "union/unionUser/deleteUnionUser")
        XCTAssertEqual(API.Guild.invite, "union/unionUser/inviteJoinUnion")
    }

    func testGuildSettingsParsing() {
        let guild = Guild(JSONObject([
            "id": "u1",
            "name": "测试公会",
            "intro": "简介",
            "isJoin": 0,
            "userStatus": 2,
            "userIdentity": 0
        ]))
        XCTAssertEqual(guild.id, "u1")
        XCTAssertEqual(guild.intro, "简介")
        XCTAssertFalse(guild.isJoinAllowed)
        XCTAssertTrue(guild.isJoined)
        XCTAssertTrue(guild.canManage)
    }
}
