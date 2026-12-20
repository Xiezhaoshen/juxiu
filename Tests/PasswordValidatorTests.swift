import XCTest
@testable import JuxiuLive

/// 密码校验的测试。
///
/// 客户端校验的目的只是「别让用户白等一次网络往返」,
/// 所以规则必须**比服务端宽松**——严格于服务端会造成
/// 「客户端说不行、服务端说行」这种最让人困惑的体验。
final class PasswordValidatorTests: XCTestCase {

    // MARK: - 基本规则

    func testEmpty() {
        XCTAssertEqual(PasswordValidator.validate(new: "", confirm: ""), .empty)
        XCTAssertEqual(PasswordValidator.validate(new: "   ", confirm: "   "), .empty)
    }

    func testTooShort() {
        XCTAssertEqual(PasswordValidator.validate(new: "abc", confirm: "abc"),
                       .tooShort(min: 6))
    }

    func testTooLong() {
        let long = String(repeating: "a", count: 21)
        XCTAssertEqual(PasswordValidator.validate(new: long, confirm: long),
                       .tooLong(max: 20))
    }

    func testValidPassword() {
        XCTAssertNil(PasswordValidator.validate(new: "abc123", confirm: "abc123"))
        XCTAssertNil(PasswordValidator.validate(new: "abcdefghijklmnopqrst", confirm: "abcdefghijklmnopqrst"),
                     "20 位是边界,应通过")
    }

    // MARK: - 确认

    func testMismatch() {
        XCTAssertEqual(PasswordValidator.validate(new: "abc123", confirm: "abc124"),
                       .mismatch)
    }

    // MARK: - 空格

    func testInternalWhitespaceRejected() {
        XCTAssertEqual(PasswordValidator.validate(new: "abc 123", confirm: "abc 123"),
                       .containsWhitespace)
        XCTAssertEqual(PasswordValidator.validate(new: "abc\t123", confirm: "abc\t123"),
                       .containsWhitespace)
    }

    func testLeadingTrailingWhitespaceIsTrimmed() {
        // 首尾空格是复制粘贴常见的,trim 后长度够就放行
        XCTAssertNil(PasswordValidator.validate(new: " abc123 ", confirm: " abc123 "))
    }

    // MARK: - 与旧密码相同

    func testSameAsOld() {
        XCTAssertEqual(PasswordValidator.validate(new: "abc123", confirm: "abc123", old: "abc123"),
                       .sameAsOld)
    }

    func testDifferentFromOld() {
        XCTAssertNil(PasswordValidator.validate(new: "abc123", confirm: "abc123", old: "xyz789"))
    }

    func testEmptyOldDoesNotTriggerSameAsOld() {
        XCTAssertNil(PasswordValidator.validate(new: "abc123", confirm: "abc123", old: ""))
    }

    // MARK: - 青少年密码

    func testTeenagerPassword() {
        XCTAssertNil(PasswordValidator.validateTeenagerPassword("1234"))
        XCTAssertNil(PasswordValidator.validateTeenagerPassword("123456"))
    }

    func testTeenagerPasswordTooShort() {
        XCTAssertEqual(PasswordValidator.validateTeenagerPassword("123"), .tooShort(min: 4))
    }

    func testTeenagerPasswordTooLong() {
        XCTAssertEqual(PasswordValidator.validateTeenagerPassword("1234567"), .tooLong(max: 6))
    }

    func testTeenagerPasswordMustBeNumeric() {
        XCTAssertEqual(PasswordValidator.validateTeenagerPassword("12ab"), .notNumeric)
    }

    func testTeenagerPasswordEmpty() {
        XCTAssertEqual(PasswordValidator.validateTeenagerPassword(""), .empty)
    }

    func testIsNumericHelper() {
        XCTAssertTrue(PasswordValidator.isNumericTeenagerPassword("1234"))
        XCTAssertFalse(PasswordValidator.isNumericTeenagerPassword("12a4"))
        XCTAssertFalse(PasswordValidator.isNumericTeenagerPassword(""))
    }

    // MARK: - 手机号

    func testPlausibleMobile() {
        XCTAssertTrue(PasswordValidator.isPlausibleMobile("13800138000"))
        XCTAssertFalse(PasswordValidator.isPlausibleMobile("1380013800"), "少一位")
        XCTAssertFalse(PasswordValidator.isPlausibleMobile("138001380001"), "多一位")
        XCTAssertFalse(PasswordValidator.isPlausibleMobile("1380013800a"))
    }
}
