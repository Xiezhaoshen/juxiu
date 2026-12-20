import XCTest
@testable import JuxiuLive

/// 个人中心数据解析的测试。
///
/// 后端 `myUserCenter` 没有文档,字段名在不同版本里换过。
/// 这里用测试把「哪些 key 认、缺了怎么兜底」固定下来,
/// 将来收紧成强类型时有据可依。
final class ProfileSnapshotTests: XCTestCase {

    private func snapshot(_ dict: [String: Any]) -> ProfileSnapshot {
        ProfileSnapshot(JSONObject(dict))
    }

    // MARK: - 结构兼容

    func testNestedUserVO() {
        let profile = snapshot([
            "userVO": ["id": "u1", "nickname": "小明", "showId": "888"],
            "userExtend": ["integralNum": 500]
        ])

        XCTAssertEqual(profile.userId, "u1")
        XCTAssertEqual(profile.nickname, "小明")
        XCTAssertEqual(profile.showIdText, "ID: 888")
        XCTAssertEqual(profile.coin, 500, accuracy: 0.001)
    }

    func testFlatStructure() {
        // 有些版本直接平铺,没有 userVO 包一层
        let profile = snapshot(["id": "u2", "nickname": "小红", "integralNum": 300])

        XCTAssertEqual(profile.userId, "u2")
        XCTAssertEqual(profile.nickname, "小红")
        XCTAssertEqual(profile.coin, 300, accuracy: 0.001)
    }

    func testNestedUserExtendInsideUser() {
        let profile = snapshot([
            "user": [
                "id": "u3",
                "nickname": "阿强",
                "userExtend": ["diamondNum": 88]
            ]
        ])

        XCTAssertEqual(profile.userId, "u3")
        XCTAssertEqual(profile.diamond, 88, accuracy: 0.001)
    }

    // MARK: - 兜底

    func testEmptySnapshot() {
        let profile = snapshot([:])

        XCTAssertEqual(profile.userId, "")
        XCTAssertEqual(profile.nickname, "未登录", "完全没数据时不能崩")
        XCTAssertEqual(profile.coin, 0, accuracy: 0.001)
    }

    func testShowIdFallsBackToUserId() {
        let profile = snapshot(["id": "u9", "nickname": "无靓号"])
        XCTAssertEqual(profile.showIdText, "ID: u9")
    }

    func testSexText() {
        XCTAssertEqual(snapshot(["sex": 1]).sexText, "男")
        XCTAssertEqual(snapshot(["sex": 2]).sexText, "女")
        XCTAssertNil(snapshot(["sex": 0]).sexText)
        XCTAssertNil(snapshot([:]).sexText)
    }

    // MARK: - 统计

    func testStatistics() {
        let profile = snapshot([
            "userExtend": ["attentionNum": 12, "fansNum": 340, "friendNum": 5]
        ])

        XCTAssertEqual(profile.followingCount, 12)
        XCTAssertEqual(profile.followerCount, 340)
        XCTAssertEqual(profile.friendCount, 5)
    }

    func testIsAnchor() {
        XCTAssertTrue(snapshot(["isAnchor": true]).isAnchor)
        XCTAssertTrue(snapshot(["userExtend": ["isShow": 1]]).isAnchor)
        XCTAssertFalse(snapshot([:]).isAnchor)
    }

    // MARK: - 格式化

    func testFormatCount() {
        XCTAssertEqual(ProfileSnapshot.formatCount(0), "0")
        XCTAssertEqual(ProfileSnapshot.formatCount(999), "999")
        XCTAssertEqual(ProfileSnapshot.formatCount(1000), "1000", "一万以下不缩写")
        XCTAssertEqual(ProfileSnapshot.formatCount(12000), "1.2万")
        XCTAssertEqual(ProfileSnapshot.formatCount(10000), "1万")
        XCTAssertEqual(ProfileSnapshot.formatCount(123456), "12万+", "十万以上不带小数")
    }

    func testFormatBalance() {
        XCTAssertEqual(ProfileSnapshot.formatBalance(0), "0")
        XCTAssertEqual(ProfileSnapshot.formatBalance(999), "999")
        XCTAssertEqual(ProfileSnapshot.formatBalance(15000), "1.5万")
        XCTAssertEqual(ProfileSnapshot.formatBalance(88.7), "89", "余额不显示小数")
    }

    func testDisplayNicknameTrimsAndFallsBack() {
        XCTAssertEqual(snapshot(["nickname": "   "]).displayNickname, "未登录")
        // JSONObject.string 会 trim 首尾空格,昵称到手时已经是干净的
        XCTAssertEqual(snapshot(["nickname": " 张三 "]).displayNickname, "张三")
    }

    // MARK: - 等级

    func testLevels() {
        let profile = snapshot([
            "userExtend": ["wealthName": "财富5", "charmName": "魅力3", "peerageName": "公爵"]
        ])

        XCTAssertEqual(profile.wealthLevel, "财富5")
        XCTAssertEqual(profile.charmLevel, "魅力3")
        XCTAssertEqual(profile.peerageLevel, "公爵")
    }

    func testLevelsWhenMissing() {
        let profile = snapshot([:])
        XCTAssertNil(profile.wealthLevel)
        XCTAssertNil(profile.peerageLevel)
        XCTAssertFalse(profile.isAnchor)
    }
}
