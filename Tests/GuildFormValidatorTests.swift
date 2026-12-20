import XCTest
@testable import JuxiuLive

/// 创建公会表单校验的测试。
///
/// 后端 `UnionDTO` 七个字段全部 required,但没有 `@NotBlank` 注解 ——
/// 服务端其实拦不住空值。所以这道校验是**唯一防线**,
/// 漏一个就会写进一条脏记录。
final class GuildFormValidatorTests: XCTestCase {

    private func validForm() -> GuildFormValidator.Form {
        var form = GuildFormValidator.Form()
        form.name = "星辰公会"
        form.avatar = "https://a.com/logo.png"
        form.anchorNumText = "5"
        form.linkman = "小明"
        form.contactWay = "13800138000"
        form.intro = "一个专注于音乐与聊天的公会"
        form.kind = .video
        return form
    }

    // MARK: - 正常

    func testValidFormPasses() {
        XCTAssertNil(GuildFormValidator.validate(validForm()))
    }

    // MARK: - 名称

    func testNameEmpty() {
        var form = validForm()
        form.name = "   "
        XCTAssertEqual(GuildFormValidator.validate(form), .nameEmpty)
    }

    func testNameTooLong() {
        var form = validForm()
        form.name = String(repeating: "公", count: 21)
        XCTAssertEqual(GuildFormValidator.validate(form), .nameTooLong(max: 20))
    }

    func testNameAtBoundary() {
        var form = validForm()
        form.name = String(repeating: "公", count: 20)
        XCTAssertNil(GuildFormValidator.validate(form), "20 个字是边界内")
    }

    // MARK: - 头像

    func testAvatarMissing() {
        var form = validForm()
        form.avatar = ""
        XCTAssertEqual(GuildFormValidator.validate(form), .avatarMissing)
    }

    // MARK: - 主播人数

    func testAnchorNumNotANumber() {
        var form = validForm()
        form.anchorNumText = "abc"
        XCTAssertEqual(GuildFormValidator.validate(form),
                       .anchorNumInvalid(min: 1, max: 10_000))
    }

    func testAnchorNumZero() {
        var form = validForm()
        form.anchorNumText = "0"
        XCTAssertEqual(GuildFormValidator.validate(form),
                       .anchorNumInvalid(min: 1, max: 10_000))
    }

    func testAnchorNumTooLarge() {
        var form = validForm()
        form.anchorNumText = "10001"
        XCTAssertEqual(GuildFormValidator.validate(form),
                       .anchorNumInvalid(min: 1, max: 10_000))
    }

    func testAnchorNumBoundaries() {
        var form = validForm()
        form.anchorNumText = "1"
        XCTAssertNil(GuildFormValidator.validate(form))
        form.anchorNumText = "10000"
        XCTAssertNil(GuildFormValidator.validate(form))
    }

    // MARK: - 联系人与方式

    func testLinkmanEmpty() {
        var form = validForm()
        form.linkman = "  "
        XCTAssertEqual(GuildFormValidator.validate(form), .linkmanEmpty)
    }

    func testContactEmpty() {
        var form = validForm()
        form.contactWay = ""
        XCTAssertEqual(GuildFormValidator.validate(form), .contactEmpty)
    }

    // MARK: - 简介

    func testIntroEmpty() {
        var form = validForm()
        form.intro = ""
        XCTAssertEqual(GuildFormValidator.validate(form), .introEmpty)
    }

    func testIntroTooLong() {
        var form = validForm()
        form.intro = String(repeating: "字", count: 201)
        XCTAssertEqual(GuildFormValidator.validate(form), .introTooLong(max: 200))
    }

    // MARK: - 参数转换

    func testParametersContainAllSevenFields() {
        let params = GuildFormValidator.parameters(validForm())

        // UnionDTO 的七个字段,少一个都会让后端写下 null
        for key in ["name", "avatar", "anchorNum", "linkman", "contactWay", "intro", "type"] {
            XCTAssertNotNil(params[key], "缺少字段 \(key)")
        }
        XCTAssertEqual(params["type"], "1", "视频公会是 type=1")
        XCTAssertEqual(params["anchorNum"], "5")
    }

    func testParametersTrimWhitespace() {
        var form = validForm()
        form.name = "  星辰  "
        let params = GuildFormValidator.parameters(form)
        XCTAssertEqual(params["name"], "星辰", "前后空格应被去掉")
    }

    func testKindRawValues() {
        XCTAssertEqual(GuildFormValidator.Kind.video.rawValue, 1)
        XCTAssertEqual(GuildFormValidator.Kind.audio.rawValue, 2)
    }

    // MARK: - 优先级

    func testFirstProblemWins() {
        // 多个字段都错时,应返回第一个(名称),这样用户从上往下改即可
        var form = validForm()
        form.name = ""
        form.linkman = ""
        form.intro = ""
        XCTAssertEqual(GuildFormValidator.validate(form), .nameEmpty)
    }
}
