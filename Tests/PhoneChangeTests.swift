import XCTest
@testable import JuxiuLive

final class PhoneChangeTests: XCTestCase {

    func testMobileValidation() {
        XCTAssertEqual(PhoneChangeService.validate(""), "请输入手机号")
        XCTAssertEqual(PhoneChangeService.validate("1380013800"), "请输入正确的手机号")
        XCTAssertEqual(PhoneChangeService.validate("23800138000"), "请输入正确的手机号")
        XCTAssertEqual(PhoneChangeService.validate("1380013800a"), "请输入正确的手机号")
        XCTAssertNil(PhoneChangeService.validate("13800138000"))
        XCTAssertNil(PhoneChangeService.validate(" 13800138000 "))
    }
}
