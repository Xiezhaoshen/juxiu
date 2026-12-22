import XCTest
@testable import JuxiuLive

final class SearchModelsTests: XCTestCase {

    func testParseUser() {
        let user = SearchUser(JSONObject([
            "id": "u1",
            "nickname": "主播A",
            "avatar": "https://example.com/a.jpg",
            "showId": "123456",
            "sex": 2,
            "age": 23,
            "signature": "hi",
            "isOnline": 1,
            "attentionStatus": 3
        ]))

        XCTAssertEqual(user.id, "u1")
        XCTAssertEqual(user.nickname, "主播A")
        XCTAssertEqual(user.avatar, "https://example.com/a.jpg")
        XCTAssertEqual(user.showId, "123456")
        XCTAssertEqual(user.sex, 2)
        XCTAssertEqual(user.age, 23)
        XCTAssertTrue(user.isOnline)
        XCTAssertEqual(user.attentionStatus, 3)
        XCTAssertEqual(user.followTitle, "互相关注")
        XCTAssertEqual(user.subtitle, "ID 123456 · 女 · 23岁 · 在线")
    }

    func testFollowStatusMapping() {
        func user(_ status: Int) -> SearchUser {
            SearchUser(JSONObject(["id": "u", "attentionStatus": status]))
        }

        XCTAssertEqual(user(0).isFollowing, false)
        XCTAssertEqual(user(1).isFollowing, false)
        XCTAssertEqual(user(2).isFollowing, true)
        XCTAssertEqual(user(3).isFollowing, true)
        XCTAssertEqual(user(2).followTitle, "已关注")
        XCTAssertEqual(user(0).followTitle, "关注")
    }

    func testSetFollowing() {
        var user = SearchUser(JSONObject(["id": "u", "attentionStatus": 0]))
        user.setFollowing(true)
        XCTAssertEqual(user.attentionStatus, 2)
        XCTAssertEqual(user.isFollowing, true)

        user.setFollowing(false)
        XCTAssertEqual(user.attentionStatus, 0)
        XCTAssertEqual(user.isFollowing, false)
    }
}
