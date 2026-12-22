import XCTest
@testable import JuxiuLive

/// 动态解析的测试。
///
/// 两个重点:
/// 1. `images` 字段的三种存法都要能解析(JSON 数组 / 逗号分隔 / 单地址)
/// 2. 相对时间在边界上的行为(刚刚 / 分钟 / 小时 / 天 / 周 / 日期)
final class DynamicPostTests: XCTestCase {

    // MARK: - 点赞 / 关注

    func testIsFollowingReadsBackendField() {
        XCTAssertTrue(DynamicPost(JSONObject(["isAtt": 1])).isFollowing)
        XCTAssertFalse(DynamicPost(JSONObject(["isAtt": 0])).isFollowing)
        XCTAssertTrue(DynamicPost(JSONObject(["isAttention": 1])).isFollowing)
        XCTAssertFalse(DynamicPost(JSONObject([:])).isFollowing)
    }

    func testToggleLike() {
        let post = DynamicPost(JSONObject(["id": "d1", "praiseNum": 2, "isPraise": 0]))
        let liked = post.toggledLike()
        XCTAssertTrue(liked.isLiked)
        XCTAssertEqual(liked.likeCount, 3)
        let unliked = liked.toggledLike()
        XCTAssertFalse(unliked.isLiked)
        XCTAssertEqual(unliked.likeCount, 2)
    }

    func testToggleFollow() {
        let post = DynamicPost(JSONObject(["id": "d1", "isAtt": 0]))
        XCTAssertTrue(post.toggledFollow().isFollowing)
        XCTAssertFalse(DynamicPost(JSONObject(["id": "d1", "isAtt": 1])).toggledFollow().isFollowing)
    }

    func testLikeNeverGoesNegative() {
        let post = DynamicPost(JSONObject(["id": "d1", "praiseNum": 0, "isPraise": 1]))
        XCTAssertEqual(post.toggledLike().likeCount, 0)
    }

    // MARK: - 图片解析

    func testImagesCommaSeparated() {
        let post = DynamicPost(JSONObject([
            "images": "https://a.com/1.jpg,https://a.com/2.jpg"
        ]))
        XCTAssertEqual(post.images.count, 2)
        XCTAssertEqual(post.images.first, "https://a.com/1.jpg")
    }

    func testImagesJSONArrayString() {
        // 数据库里存的是 JSON 字符串的情况
        let post = DynamicPost(JSONObject([
            "images": "[\"https://a.com/1.jpg\",\"https://a.com/2.jpg\"]"
        ]))
        XCTAssertEqual(post.images, ["https://a.com/1.jpg", "https://a.com/2.jpg"])
    }

    func testImagesNativeArray() {
        let post = DynamicPost(JSONObject([
            "images": ["https://a.com/1.jpg", "https://a.com/2.jpg"]
        ]))
        XCTAssertEqual(post.images.count, 2)
    }

    func testImagesArrayOfObjects() {
        let post = DynamicPost(JSONObject([
            "images": [["url": "https://a.com/1.jpg"], ["src": "https://b.com/2.jpg"]]
        ]))
        XCTAssertEqual(post.images, ["https://a.com/1.jpg", "https://b.com/2.jpg"])
    }

    func testImagesSingleURL() {
        let post = DynamicPost(JSONObject(["images": "https://a.com/only.jpg"]))
        XCTAssertEqual(post.images, ["https://a.com/only.jpg"])
    }

    func testImagesEmptyOrNil() {
        XCTAssertTrue(DynamicPost(JSONObject([:])).images.isEmpty)
        XCTAssertTrue(DynamicPost(JSONObject(["images": ""])).images.isEmpty)
        XCTAssertTrue(DynamicPost(JSONObject(["images": "   "])).images.isEmpty)
        XCTAssertTrue(DynamicPost(JSONObject(["images": NSNull()])).images.isEmpty)
    }

    func testImagesFiltersInvalidEntries() {
        // 非 http 开头的残留、空串都应被丢掉,不能塞给图片加载器
        let post = DynamicPost(JSONObject([
            "images": "https://a.com/1.jpg,,not-a-url,https://a.com/2.jpg"
        ]))
        XCTAssertEqual(post.images, ["https://a.com/1.jpg", "https://a.com/2.jpg"])
    }

    // MARK: - 相对时间

    private func date(_ string: String) -> Date {
        DynamicPost.parse(string)!
    }

    private let sample = "2026-12-20 12:00:00"

    func testJustNow() {
        let now = date("2026-12-20 12:00:30")
        XCTAssertEqual(DynamicPost.relativeTime(from: sample, now: now), "刚刚")
    }

    func testFutureTimeShowsJustNow() {
        // 服务端时钟比本地快,不该显示「-1 分钟前」
        let now = date("2026-12-20 11:59:00")
        XCTAssertEqual(DynamicPost.relativeTime(from: sample, now: now), "刚刚")
    }

    func testMinutes() {
        let now = date("2026-12-20 12:05:00")
        XCTAssertEqual(DynamicPost.relativeTime(from: sample, now: now), "5 分钟前")
    }

    func testHours() {
        let now = date("2026-12-20 15:00:00")
        XCTAssertEqual(DynamicPost.relativeTime(from: sample, now: now), "3 小时前")
    }

    func testDays() {
        let now = date("2026-12-23 12:00:00")
        XCTAssertEqual(DynamicPost.relativeTime(from: sample, now: now), "3 天前")
    }

    func testWeeks() {
        let now = date("2027-01-05 12:00:00")
        XCTAssertEqual(DynamicPost.relativeTime(from: sample, now: now), "2 周前")
    }

    func testOverMonthShowsDate() {
        let now = date("2027-03-01 12:00:00")
        XCTAssertEqual(DynamicPost.relativeTime(from: sample, now: now), "2026-12-20")
    }

    func testUnparsableTimeFallsBackToRaw() {
        XCTAssertEqual(DynamicPost.relativeTime(from: "昨天"), "昨天")
        XCTAssertEqual(DynamicPost.relativeTime(from: ""), "")
    }

    // MARK: - 字段

    func testCountsAndFlags() {
        let post = DynamicPost(JSONObject([
            "praiseNum": 12,
            "discussNum": 3,
            "isPraise": 1,
            "isAttention": true
        ]))

        XCTAssertEqual(post.likeCount, 12)
        XCTAssertEqual(post.commentCount, 3)
        XCTAssertTrue(post.isLiked)
        XCTAssertTrue(post.isFollowing)
    }

    func testNicknameFallback() {
        XCTAssertEqual(DynamicPost(JSONObject([:])).nickname, "用户")
    }
}
