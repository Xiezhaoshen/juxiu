import XCTest
@testable import JuxiuLive

/// 社交关系模型测试。
final class SocialRelationsModelsTests: XCTestCase {

    func testSocialUserParsingAndFollowState() {
        var user = SocialUser(JSONObject([
            "id": "u1",
            "nickname": "主播A",
            "avatar": "https://example.com/a.jpg",
            "showId": "123456",
            "sex": 2,
            "signature": "hi",
            "isOnline": 1,
            "attentionStatus": 3
        ]))

        XCTAssertEqual(user.id, "u1")
        XCTAssertEqual(user.nickname, "主播A")
        XCTAssertEqual(user.followButtonTitle, "互相关注")
        XCTAssertTrue(user.isFollowing)
        XCTAssertEqual(user.subtitle, "ID 123456 · 女 · 在线")

        user.setFollowing(false)
        XCTAssertEqual(user.attentionStatus, 1, "互关取消后回到「对方关注了你」")
        XCTAssertFalse(user.isFollowing)
        XCTAssertEqual(user.followButtonTitle, "关注")

        user.setFollowing(true)
        XCTAssertEqual(user.attentionStatus, 3)
        user.setFollowing(false)
        XCTAssertEqual(user.attentionStatus, 1)
    }

    func testFollowStatusTransitions() {
        var none = SocialUser(JSONObject(["id": "u", "attentionStatus": 0]))
        none.setFollowing(true)
        XCTAssertEqual(none.attentionStatus, 2)

        var followedYou = SocialUser(JSONObject(["id": "u", "attentionStatus": 1]))
        followedYou.setFollowing(true)
        XCTAssertEqual(followedYou.attentionStatus, 3)

        var following = SocialUser(JSONObject(["id": "u", "attentionStatus": 2]))
        following.setFollowing(false)
        XCTAssertEqual(following.attentionStatus, 0)
    }

    func testVisitorFields() {
        let user = SocialUser(JSONObject([
            "id": "u3",
            "nickname": "访客",
            "visitNum": 4,
            "visitTime": "2026-01-01 12:00:00"
        ]))
        XCTAssertEqual(user.visitNum, 4)
        XCTAssertEqual(user.visitTime, "2026-01-01 12:00:00")
    }

    func testProfileSnapshot() {
        let profile = SocialProfileSnapshot(JSONObject([
            "id": "u1",
            "nickname": "小明",
            "avatar": "https://example.com/a.jpg",
            "showId": "88888",
            "isPretty": 1,
            "sex": 1,
            "attentionNum": 10,
            "fansNum": 20,
            "visitorNum": 3,
            "isAtt": 1,
            "interestTagIds": "1,2",
            "interestTagNames": "音乐,运动",
            "voiceUrl": "https://example.com/v.m4a",
            "voiceDuration": 8
        ]))

        XCTAssertEqual(profile.userId, "u1")
        XCTAssertEqual(profile.idText, "靓号：88888")
        XCTAssertTrue(profile.isAtt)
        XCTAssertEqual(profile.attentionNum, 10)
        XCTAssertEqual(profile.fansNum, 20)
        XCTAssertEqual(profile.visitorNum, 3)
        XCTAssertEqual(profile.interestTags, ["音乐", "运动"])
        XCTAssertEqual(profile.voiceDuration, 8)
    }

    func testProfileSnapshotNotPrettyUsesID() {
        let profile = SocialProfileSnapshot(JSONObject([
            "id": "u1",
            "showId": "123",
            "isPretty": 0
        ]))
        XCTAssertEqual(profile.idText, "ID：123")
    }

    func testFriendApplyItem() {
        var item = FriendApplyItem(JSONObject([
            "id": "bf1",
            "userId": "applicant",
            "toUserId": "me",
            "type": 1,
            "applyStatus": 0,
            "userName": "申请人",
            "userAvatar": "https://example.com/u.jpg",
            "relationName": "CP",
            "goodsName": "心动礼物"
        ]))

        XCTAssertEqual(item.id, "bf1")
        XCTAssertEqual(item.relationDisplayName, "CP")
        XCTAssertEqual(item.inviteText(for: .received), "邀请您成为CP")
        XCTAssertEqual(item.inviteText(for: .sent), "邀请Ta成为CP")
        XCTAssertEqual(item.counterpartId(for: .received), "applicant")
        XCTAssertEqual(item.counterpartId(for: .sent), "me")
        XCTAssertTrue(item.isPending)
        XCTAssertEqual(item.statusText, "等待同意")

        item.applyStatus = 2
        XCTAssertFalse(item.isPending)
        XCTAssertEqual(item.statusText, "已拒绝")
    }

    func testBestFriendSnapshot() {
        let snapshot = BestFriendSnapshot(JSONObject([
            "leftUserId": "u1",
            "leftUserName": "我",
            "leftUserAvatar": "https://example.com/me.jpg",
            "rightUserId": "u2",
            "rightUserName": "TA",
            "rightUserAvatar": "https://example.com/ta.jpg",
            "dayNum": 12,
            "grade": 3,
            "friendNum": 4,
            "friendList": [
                [
                    "userId": "u3",
                    "userName": "挚友",
                    "userAvatar": "https://example.com/f.jpg",
                    "dayNum": 5,
                    "grade": 2,
                    "relationName": "挚友"
                ]
            ]
        ]))

        XCTAssertTrue(snapshot.hasPartner)
        XCTAssertEqual(snapshot.partnerSummary, "Lv.3 CP · 相伴12天")
        XCTAssertEqual(snapshot.friendNum, 4)
        XCTAssertEqual(snapshot.friends.count, 1)
        XCTAssertEqual(snapshot.friends.first?.userId, "u3")
        XCTAssertEqual(snapshot.friends.first?.subtitle, "Lv.2 · 挚友 · 一起5天")
    }

    func testPatRelationPrefersToUserId() {
        let relation = SocialPatRelation(JSONObject([
            "userId": "owner",
            "toUserId": "friend",
            "userName": "对方",
            "relationName": "拍拍",
            "dayNum": 3,
            "integralNum": "100",
            "expireTime": "2026-12-31"
        ]))
        XCTAssertEqual(relation.toUserId, "friend")
        XCTAssertEqual(relation.userName, "对方")
        XCTAssertTrue(relation.subtitle.contains("拍拍"))
        XCTAssertTrue(relation.subtitle.contains("100星币"))
    }
}
