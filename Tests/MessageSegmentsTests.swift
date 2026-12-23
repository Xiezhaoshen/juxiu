import XCTest
@testable import JuxiuLive

/// 消息分段(赞 / 评论)解析与过滤测试。
final class MessageSegmentsTests: XCTestCase {

    func testEndpointPath() {
        XCTAssertEqual(API.MessageSegments.interactionList, "message/interactMessageList")
    }

    func testKindTypes() {
        XCTAssertEqual(MessageSegmentKind.likes.rawValue, 4)
        XCTAssertEqual(MessageSegmentKind.comments.rawValue, 5)
        XCTAssertEqual(MessageSegmentKind.likes.title, "收到的赞")
        XCTAssertEqual(MessageSegmentKind.comments.title, "收到评论")
    }

    func testParseInteractRow() {
        let item = MessageSegmentItem(JSONObject([
            "id": "m1",
            "type": 5,
            "userId": "u9",
            "nickname": "小明",
            "avatar": "https://example.com/a.png",
            "content": "评论了你的动态",
            "skipResourceContent": "今天天气不错",
            "resourceId": "d1",
            "createData": "2026-12-20 11:30:00"
        ]))

        XCTAssertEqual(item.id, "m1")
        XCTAssertEqual(item.type, 5)
        XCTAssertEqual(item.senderId, "u9")
        XCTAssertEqual(item.senderName, "小明")
        XCTAssertEqual(item.avatar, "https://example.com/a.png")
        XCTAssertEqual(item.resourceId, "d1")
        XCTAssertEqual(item.text, "评论了你的动态：今天天气不错")
        XCTAssertEqual(item.displayTime, "2026-12-20 11:30:00")
    }

    func testFilterOnlyReturnsRequestedType() {
        let rows = [
            MessageSegmentItem(JSONObject(["id": "1", "type": 2])),
            MessageSegmentItem(JSONObject(["id": "2", "type": 3])),
            MessageSegmentItem(JSONObject(["id": "3", "type": 4])),
            MessageSegmentItem(JSONObject(["id": "4", "type": 5])),
            MessageSegmentItem(JSONObject(["id": "5", "type": 4]))
        ]
        XCTAssertEqual(MessageSegmentsService.filter(rows, for: .likes).map { $0.id }, ["2", "3", "5"],
                       "赞评论(type 3)与赞动态(type 4)都归到赞消息")
        XCTAssertEqual(MessageSegmentsService.filter(rows, for: .comments).map { $0.id }, ["4"])
    }

    func testEmptyContentFallbacks() {
        let item = MessageSegmentItem(JSONObject([
            "type": 4,
            "content": "",
            "skipResourceContent": ""
        ]))
        XCTAssertEqual(item.text, "互动消息")
        XCTAssertEqual(item.senderName, "用户")
    }
}
