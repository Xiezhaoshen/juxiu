import XCTest
@testable import JuxiuLive

final class PayPasswordTests: XCTestCase {

    func testSixDigitsValidation() {
        XCTAssertTrue(PayPasswordPolicy.isSixDigits("123456"))
        XCTAssertFalse(PayPasswordPolicy.isSixDigits("12345"))
        XCTAssertFalse(PayPasswordPolicy.isSixDigits("1234567"))
        XCTAssertFalse(PayPasswordPolicy.isSixDigits("12a456"))
    }

    func testNonASCIIDigitsAreRejected() {
        XCTAssertFalse(PayPasswordPolicy.isSixDigits("１２３４５６"))
    }

    func testSettingDoesNotRequireOldPassword() {
        XCTAssertNil(PayPasswordPolicy.validate(
            isChange: false,
            oldPassword: "",
            newPassword: "123456",
            confirmPassword: "123456"
        ))
    }

    func testChangingRequiresOldPassword() {
        XCTAssertEqual(PayPasswordPolicy.validate(
            isChange: true,
            oldPassword: "",
            newPassword: "123456",
            confirmPassword: "123456"
        ), .oldEmpty)
    }

    func testInvalidNewPassword() {
        XCTAssertEqual(PayPasswordPolicy.validate(
            isChange: true,
            oldPassword: "123456",
            newPassword: "12345",
            confirmPassword: "12345"
        ), .invalidFormat)
    }

    func testMismatch() {
        XCTAssertEqual(PayPasswordPolicy.validate(
            isChange: true,
            oldPassword: "123456",
            newPassword: "123456",
            confirmPassword: "654321"
        ), .mismatch)
    }

    func testStatusFromAccountResponse() {
        XCTAssertTrue(PayPasswordStatus(JSONObject(["payPassword": "hashed"])).hasPassword)
        XCTAssertFalse(PayPasswordStatus(JSONObject(["payPassword": ""])).hasPassword)
        XCTAssertFalse(PayPasswordStatus(JSONObject([:])).hasPassword)
    }
}
