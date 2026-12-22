import XCTest
@testable import JuxiuLive

final class UserExtendTests: XCTestCase {

    func testFlexibleIntDecoding() throws {
        XCTAssertEqual(try JSONDecoder().decode(FlexibleInt.self, from: Data("1".utf8)).value, 1)
        XCTAssertEqual(try JSONDecoder().decode(FlexibleInt.self, from: Data("\"1\"".utf8)).value, 1)
        XCTAssertEqual(try JSONDecoder().decode(FlexibleInt.self, from: Data("true".utf8)).value, 1)
    }

    func testUserExtendPaths() {
        XCTAssertEqual(API.UserExtend.detail, "user/userExtend/detail")
        XCTAssertEqual(API.UserExtend.isChat, "user/userExtend/getUserIsChat")
        XCTAssertEqual(API.UserExtend.isClearLevel, "user/userExtend/isClearLevel")
        XCTAssertEqual(API.UserExtend.isShowGame, "user/userExtend/isShowGame")
        XCTAssertEqual(API.UserExtend.isTeenager, "user/userExtend/isTeenager")
        XCTAssertEqual(API.UserExtend.ligatureUsers, "user/userExtend/ligatureUserList")
        XCTAssertEqual(API.UserExtend.setDescr, "user/userFollowersFans/setDescr")
        XCTAssertEqual(API.UserExtend.removeRelation, "user/userRelation/removeRelation")
        XCTAssertEqual(API.UserExtend.directShielding, "user/userShielding/directShieldingList")
        XCTAssertEqual(API.UserExtend.forgetPwd, "user/forgetPwd")
        XCTAssertEqual(API.UserExtend.clearCharmLevel, "level/levelCharm/clearCharmLevel")
        XCTAssertEqual(API.UserExtend.clearWealthLevel, "level/levelWealth/clearWealthLevel")
    }
}
