import XCTest
@testable import JuxiuLive

final class CommentReplyAndRelationsTests: XCTestCase {

    func testDynamicReplyParsing() {
        let reply = DynamicReply(JSONObject([
            "commentId": "r1",
            "userId": "u2",
            "nickName": "小明",
            "userAvatar": "https://example.com/a.png",
            "content": "收到",
            "createTime": "2026-12-22 20:00:00",
            "replyCommentUserNickName": "主播"
        ]))
        XCTAssertEqual(reply.id, "r1")
        XCTAssertEqual(reply.userId, "u2")
        XCTAssertEqual(reply.nickname, "小明")
        XCTAssertEqual(reply.avatar, "https://example.com/a.png")
        XCTAssertEqual(reply.content, "收到")
        XCTAssertEqual(reply.replyToName, "主播")
        XCTAssertEqual(reply.displayContent, "收到")
    }

    func testCommentReplyCount() {
        let comment = DynamicComment(JSONObject(["id": "c1", "replyNum": 3]))
        XCTAssertEqual(comment.replyCount, 3)
        let fallback = DynamicComment(JSONObject(["id": "c2", "commentNum": 5]))
        XCTAssertEqual(fallback.replyCount, 5)
        XCTAssertEqual(DynamicComment(JSONObject(["id": "c3"])).replyCount, 0)
    }

    func testBestFriendRelieveStatus() {
        XCTAssertTrue(BestFriendRelieveStatus(JSONObject(["status": 1])).canRelieve)
        XCTAssertTrue(BestFriendRelieveStatus(JSONObject(["status": 2])).canCancelRelieve)
        let none = BestFriendRelieveStatus(JSONObject(["status": 0]))
        XCTAssertFalse(none.canRelieve)
        XCTAssertFalse(none.canCancelRelieve)
        XCTAssertEqual(BestFriendRelieveStatus(JSONObject(["status": 2, "surplusDuration": "01:59:30"])).surplusDuration,
                       "01:59:30")
    }

    func testGuildManagerParsing() {
        let manager = GuildManager(JSONObject([
            "id": "u1",
            "nickName": "管理员A",
            "userAvatar": "https://example.com/m.png",
            "showId": "123456"
        ]))
        XCTAssertEqual(manager.userId, "u1")
        XCTAssertEqual(manager.nickname, "管理员A")
        XCTAssertEqual(manager.showId, "123456")
        XCTAssertEqual(manager.avatar, "https://example.com/m.png")
    }

    func testNewEndpointPaths() {
        XCTAssertEqual(API.Dynamic.commentReplies, "dynamic/dynamicComment/queryCommentReply")
        XCTAssertEqual(API.Dynamic.writeReply, "dynamic/dynamicComment/writeReply")
        XCTAssertEqual(API.Guild.managers, "union/unionUser/unionManagerList")
        XCTAssertEqual(API.Guild.setManager, "union/unionUser/setManager")
        XCTAssertEqual(API.Guild.cancelManager, "union/unionUser/cancelManager")
        XCTAssertEqual(API.Social.relieveStatus, "user/userBestFriendRelieve/relieveStatus")
        XCTAssertEqual(API.Social.addRelieve, "user/userBestFriendRelieve/addRelieve")
        XCTAssertEqual(API.Social.deleteRelieve, "user/userBestFriendRelieve/deleteRelieve")
    }
}
