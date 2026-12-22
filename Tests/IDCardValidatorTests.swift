import XCTest
@testable import JuxiuLive

/// 身份证 / 手机号校验的测试。
///
/// 这几条规则是「用户点了提交才会知道错」的那种 —— 本地验不住,
/// 就要多发一次请求、多等一轮网络,后端还会再报一遍同样的错。
/// 所以校验位这种细节也必须自己算对。
final class IDCardValidatorTests: XCTestCase {

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        return calendar
    }()

    /// 固定「今天」为 2026-12-22,避免测试随真实日期漂移。
    private var now: Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 22
        return calendar.date(from: components) ?? Date()
    }

    private func validate(_ value: String) -> IDCardValidator.Invalid? {
        IDCardValidator.validate(value, now: now, calendar: calendar)
    }

    // MARK: - 基本拦截

    func testEmpty() {
        XCTAssertEqual(validate(""), .empty)
        XCTAssertEqual(validate("   "), .empty)
    }

    func testWrongLength() {
        XCTAssertEqual(validate("11010119900307123"), .wrongLength)
        XCTAssertEqual(validate("1101011990030712331"), .wrongLength)
    }

    func testIllegalCharacters() {
        // 前 17 位必须是数字(注意保持 18 位,否则会先被长度规则拦下)
        XCTAssertEqual(validate("1101011990030712A3"), .illegalCharacters)
        // 末位只接受数字或 X
        XCTAssertEqual(validate("11010119900307123A"), .illegalCharacters)
    }

    // MARK: - 校验位

    func testValidCards() {
        XCTAssertNil(validate("110101199003071233"))
        XCTAssertNil(validate("310101198805123456"))
    }

    func testBadChecksum() {
        // 正确校验位是 3,这里改成 4
        XCTAssertEqual(validate("110101199003071234"), .badChecksum)
    }

    func testLowercaseXAccepted() {
        // 校验位为 X 的号码,用户手输小写也该通过(android 那边先 toLowerCase)
        XCTAssertNil(validate("11010119900307125X"))
        XCTAssertNil(validate("11010119900307125x"))
    }

    // MARK: - 出生日期与年龄

    func testBadBirthday() {
        // 月份 13 不存在
        XCTAssertEqual(validate("110101199013071233"), .badBirthday)
        // 2 月 30 日:Calendar 会进位成 3 月 2 日,必须被识别为非法
        XCTAssertEqual(validate("110101199002301233"), .badBirthday)
    }

    func testUnderage() {
        // 2015-01-01 出生,2026-12-22 时 11 岁
        XCTAssertEqual(validate("44010620150101001X"), .underage)
    }

    // MARK: - 手机号

    func testPhoneEmpty() {
        XCTAssertEqual(IDCardValidator.phoneError(""), "请输入手机号码")
    }

    func testPhoneInvalid() {
        XCTAssertEqual(IDCardValidator.phoneError("12345"), "请输入正确的手机号码")
        XCTAssertEqual(IDCardValidator.phoneError("23812345678"), "请输入正确的手机号码")
        XCTAssertEqual(IDCardValidator.phoneError("138123456789"), "请输入正确的手机号码")
        XCTAssertEqual(IDCardValidator.phoneError("1381234567a"), "请输入正确的手机号码")
    }

    func testPhoneValid() {
        XCTAssertNil(IDCardValidator.phoneError("13812345678"))
        XCTAssertNil(IDCardValidator.phoneError("19912345678"))
        XCTAssertNil(IDCardValidator.phoneError(" 13812345678 "))
    }
}
