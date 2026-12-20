import XCTest
@testable import JuxiuLive

/// 动态发布校验的测试。
///
/// 重点在 `images` 的格式:后端字段类型是 `Object`,实际存的是
/// **逗号分隔字符串**。传数组会导致字段丢失,而且不报错 ——
/// 表现为「发布了但看不到图」。
final class DynamicComposeValidatorTests: XCTestCase {

    private func draft(content: String = "今天天气不错",
                       images: [String] = ["https://a.com/1.jpg"]) -> DynamicComposeValidator.Draft {
        DynamicComposeValidator.Draft(content: content, imageURLs: images)
    }

    // MARK: - 正文

    func testContentEmpty() {
        XCTAssertEqual(DynamicComposeValidator.validate(draft(content: "")), .contentEmpty)
        XCTAssertEqual(DynamicComposeValidator.validate(draft(content: "   \n ")), .contentEmpty)
    }

    func testContentTooLong() {
        let long = String(repeating: "字", count: 501)
        XCTAssertEqual(DynamicComposeValidator.validate(draft(content: long)),
                       .contentTooLong(max: 500))
    }

    func testContentAtBoundary() {
        let edge = String(repeating: "字", count: 500)
        XCTAssertNil(DynamicComposeValidator.validate(draft(content: edge)))
    }

    // MARK: - 图片

    func testImagesEmpty() {
        XCTAssertEqual(DynamicComposeValidator.validate(draft(images: [])), .imagesEmpty)
    }

    func testImagesTooMany() {
        let urls = (0..<10).map { "https://a.com/\($0).jpg" }
        XCTAssertEqual(DynamicComposeValidator.validate(draft(images: urls)),
                       .imagesTooMany(max: 9))
    }

    func testImagesAtBoundary() {
        let urls = (0..<9).map { "https://a.com/\($0).jpg" }
        XCTAssertNil(DynamicComposeValidator.validate(draft(images: urls)),
                     "9 张是后端允许的上限")
    }

    // MARK: - 拼接格式

    func testJoinedImagesUsesComma() {
        let joined = DynamicComposeValidator.joinedImages([
            "https://a.com/1.jpg",
            "https://a.com/2.jpg"
        ])
        XCTAssertEqual(joined, "https://a.com/1.jpg,https://a.com/2.jpg")
    }

    func testJoinedImagesDropsEmpty() {
        let joined = DynamicComposeValidator.joinedImages([
            "https://a.com/1.jpg", "", "   ", "https://a.com/2.jpg"
        ])
        XCTAssertEqual(joined, "https://a.com/1.jpg,https://a.com/2.jpg")
    }

    func testJoinedImagesSingle() {
        XCTAssertEqual(DynamicComposeValidator.joinedImages(["https://a.com/1.jpg"]),
                       "https://a.com/1.jpg")
    }

    // MARK: - 参数

    func testParametersMatchBackendFields() {
        let params = DynamicComposeValidator.parameters(draft())

        for key in ["type", "content", "images", "isPosition"] {
            XCTAssertNotNil(params[key], "缺少字段 \(key)")
        }
        XCTAssertEqual(params["type"], "1", "图片动态 type=1")
        XCTAssertEqual(params["isPosition"], "0", "默认不显示位置")
        XCTAssertEqual(params["images"], "https://a.com/1.jpg")
    }

    func testParametersTrimContent() {
        let params = DynamicComposeValidator.parameters(draft(content: "  你好  "))
        XCTAssertEqual(params["content"], "你好")
    }
}
