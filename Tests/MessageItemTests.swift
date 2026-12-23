import XCTest
@testable import JuxiuLive

/// 消息条目的测试。
///
/// 重点在「三个接口字段名不一致」时的兜底,以及时间展示的边界
/// (今天 / 昨天 / 更早)。
final class MessageItemTests: XCTestCase {

    private func item(_ dict: [String: Any]) -> MessageItem {
        MessageItem(JSONObject(dict))
    }

    // MARK: - 字段兜底

    func testConversationFields() {
        let message = item([
            "id": "m1",
            "nickname": "主播A",
            "content": "在吗",
            "createTime": "2026-12-20 11:00:00",
            "userImage": "https://a.com/a.jpg"
        ])

        XCTAssertEqual(message.title, "主播A")
        XCTAssertEqual(message.content, "在吗")
        XCTAssertEqual(message.avatar, "https://a.com/a.jpg")
    }

    func testInteractionPrefersUserAvatarOverContentImage() {
        let message = item([
            "title": "赞了你的动态",
            "avatar": "https://a.com/user.jpg",
            "imgUrl": "https://a.com/content.jpg"
        ])

        XCTAssertEqual(message.avatar, "https://a.com/user.jpg")
    }

    func testInteractionRoutingFields() {
        let commented = item([
            "type": 5,
            "userId": "u1",
            "resourceId": "d1",
            "postDelFlag": 0
        ])
        XCTAssertEqual(commented.type, 5)
        XCTAssertEqual(commented.senderId, "u1")
        XCTAssertEqual(commented.resourceId, "d1")
        XCTAssertFalse(commented.isPostDeleted)

        let deleted = item(["type": 4, "resourceId": "d2", "postDelFlag": 1])
        XCTAssertTrue(deleted.isPostDeleted)
    }

    func testSystemFields() {
        let message = item([
            "title": "系统通知",
            "message": "你的提现已到账",
            "sendTime": "2026-12-20 09:00:00"
        ])

        XCTAssertEqual(message.title, "系统通知")
        XCTAssertEqual(message.content, "你的提现已到账")
        XCTAssertEqual(message.time, "2026-12-20 09:00:00")
    }

    func testTitleFallback() {
        XCTAssertEqual(item([:]).title, "通知", "缺标题时不能显示空白")
    }

    // MARK: - 已读

    func testReadFlagVariants() {
        XCTAssertTrue(item(["isRead": true]).isRead)
        XCTAssertFalse(item(["isRead": false]).isRead)
        XCTAssertTrue(item(["status": 1]).isRead)
        XCTAssertFalse(item(["status": 0]).isRead)
    }

    func testMissingReadFlagDefaultsToRead() {
        // 缺字段时按已读处理,否则列表会满屏红点
        XCTAssertTrue(item([:]).isRead)
    }

    func testUnreadCountFallback() {
        XCTAssertEqual(item(["unreadNum": 5]).unreadCount, 5)
        XCTAssertEqual(item(["isRead": false]).unreadCount, 1, "未读且有计数缺失时至少是 1")
        XCTAssertEqual(item(["isRead": true]).unreadCount, 0)
    }

    // MARK: - 时间展示

    func testTodayShowsTime() {
        let message = item(["createTime": "2026-12-20 11:30:00"])
        let now = DynamicPost.parse("2026-12-20 18:00:00")!

        XCTAssertEqual(message.displayTime(now: now), "11:30")
    }

    func testYesterday() {
        let message = item(["createTime": "2026-12-19 11:30:00"])
        let now = DynamicPost.parse("2026-12-20 18:00:00")!

        XCTAssertEqual(message.displayTime(now: now), "昨天")
    }

    func testOlderShowsDate() {
        let message = item(["createTime": "2026-12-01 11:30:00"])
        let now = DynamicPost.parse("2026-12-20 18:00:00")!

        XCTAssertEqual(message.displayTime(now: now), "12-01")
    }

    func testUnparsableTimeReturnsEmpty() {
        XCTAssertEqual(item(["createTime": "几天前"]).displayTime(), "")
        XCTAssertEqual(item([:]).displayTime(), "")
    }

    // MARK: - 分类

    func testCategoryPaths() {
        XCTAssertEqual(MessageCategory.interaction.path, API.Message.interactionList)
        XCTAssertEqual(MessageCategory.system.path, API.Message.systemList)
    }

    func testCategoryOrderStable() {
        // segmented 的下标直接映射 rawValue,顺序不能变
        XCTAssertEqual(MessageCategory.allCases.map(\.rawValue), [0, 1])
    }
}
