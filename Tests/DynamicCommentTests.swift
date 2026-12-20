import XCTest
@testable import JuxiuLive

/// 评论模型与校验的测试。
final class DynamicCommentTests: XCTestCase {

    private func comment(_ dict: [String: Any]) -> DynamicComment {
        DynamicComment(JSONObject(dict))
    }

    // MARK: - 解析

    func testParsing() {
        let item = comment([
            "id": "c1",
            "userId": "u1",
            "nickname": "小明",
            "content": "好看",
            "createTime": "2026-12-20 10:00:00"
        ])

        XCTAssertEqual(item.id, "c1")
        XCTAssertEqual(item.userId, "u1")
        XCTAssertEqual(item.nickname, "小明")
        XCTAssertEqual(item.content, "好看")
    }

    func testNicknameFallback() {
        XCTAssertEqual(comment([:]).nickname, "用户")
    }

    func testEmptyContentIsMarked() {
        // 空评论不该渲染成一行空白,用户会以为界面坏了
        XCTAssertEqual(comment(["content": "   "]).displayContent, "[空评论]")
    }

    func testContentIsTrimmedForDisplay() {
        // JSONObject.string 本身就会 trim,所以内容到手时已去首尾空格。
        // 这里锁定这个行为 —— 评论内容首尾空格没有意义,trim 掉更合适。
        let item = comment(["content": " 好看 "])
        XCTAssertEqual(item.content, "好看")
        XCTAssertEqual(item.displayContent, "好看")
    }

    // MARK: - 时间

    func testRelativeTimeUsesSharedParser() {
        let item = comment(["createTime": "2026-12-20 11:00:00"])
        let now = DynamicPost.parse("2026-12-20 12:00:00")!
        XCTAssertEqual(DynamicPost.relativeTime(from: item.createTime, now: now), "1 小时前")
    }

    // MARK: - 输入校验

    func testEmptyComment() {
        XCTAssertEqual(CommentValidator.validate(""), .empty)
        XCTAssertEqual(CommentValidator.validate("   "), .empty)
    }

    func testTooLongComment() {
        let long = String(repeating: "字", count: 201)
        XCTAssertEqual(CommentValidator.validate(long), .tooLong(max: 200))
    }

    func testBoundaryLength() {
        let edge = String(repeating: "字", count: 200)
        XCTAssertNil(CommentValidator.validate(edge))
    }

    func testNormalComment() {
        XCTAssertNil(CommentValidator.validate("好看"))
    }

    // MARK: - 接口路径

    func testCommentPaths() {
        XCTAssertEqual(API.Dynamic.comments, "dynamic/dynamicComment/list")
        XCTAssertEqual(API.Dynamic.comment, "dynamic/dynamicComment/writeComment")
    }
}
