import XCTest
@testable import JuxiuLive

/// 靓号登录测试。
final class LoginIdTests: XCTestCase {

    func testShowIdLoginPath() {
        XCTAssertEqual(API.Account.loginByShowID, "user/loginByShowId")
    }

    func testShowIdLoginParameters() {
        let params = LoginService.showIdLoginParameters(showId: "12345678", password: "secret")

        XCTAssertEqual(params["showId"], "12345678")
        XCTAssertEqual(params["password"], "secret")
        XCTAssertEqual(params["client"], String(AppConfig.clientId))
    }
}
