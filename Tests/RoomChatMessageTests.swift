import XCTest
@testable import JuxiuLive

/// 公屏消息渲染测试(对应安卓 `RoomChatMessageAdapter`)。
final class RoomChatMessageTests: XCTestCase {

    func testChatRendersSenderAndText() {
        let message = ChatMessage(sender: "主播A", text: "大家好", isSelf: false)
        XCTAssertEqual(message.rendered.string, "主播A  大家好")
    }

    func testImageMessageKeepsURLAndShowsPlaceholder() {
        let message = ChatMessage(sender: "小明", text: "  [图片]", isSelf: false,
                                  kind: .image,
                                  imageURL: "https://example.com/a.jpg")
        XCTAssertEqual(message.kind, .image)
        XCTAssertEqual(message.imageURL, "https://example.com/a.jpg")
        XCTAssertEqual(message.rendered.string, "小明    [图片]")
    }

    func testEnterRoomMessage() {
        let message = ChatMessage(sender: "小明", text: "", isSelf: false, kind: .enterRoom)
        XCTAssertEqual(message.rendered.string, "欢迎 小明 进入房间")
    }

    func testAnnouncementHasNoSenderPrefix() {
        let room = ChatMessage(sender: "", text: "房间公告内容", isSelf: false, kind: .announcement)
        XCTAssertEqual(room.rendered.string, "房间公告内容")

        let platform = ChatMessage(sender: "", text: "平台公告", isSelf: false,
                                   kind: .platformAnnouncement)
        XCTAssertEqual(platform.rendered.string, "平台公告")
    }

    func testFollowAndAttentionMessages() {
        let follow = ChatMessage(sender: "小明", text: " 跟随 小红 来了", isSelf: false, kind: .follow)
        XCTAssertEqual(follow.rendered.string, "小明 跟随 小红 来了")

        let attention = ChatMessage(sender: "小明", text: " 关注了主播 主播A", isSelf: false,
                                    kind: .attention)
        XCTAssertEqual(attention.rendered.string, "小明 关注了主播 主播A")
    }

    func testPayloadNameFallsBackToSenderID() {
        XCTAssertEqual(RoomViewController.payloadName(["userName": "小明"], fallback: "u1"), "小明")
        XCTAssertEqual(RoomViewController.payloadName(["nickname": "  "], fallback: "u1"), "u1")
        XCTAssertEqual(RoomViewController.payloadName([:], fallback: "u1"), "u1")
    }
}
