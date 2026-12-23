import XCTest
@testable import JuxiuLive

/// 首页轮播合并(place=1 与 place=6)的测试。
final class HomeBannerTests: XCTestCase {

    func testMergeKeepsOrderAndDropsDuplicateIDs() {
        let merged = HomeViewModel.mergeBanners([
            ["id": "a", "image": "https://a.com/1.png"],
            ["id": "b", "image": "https://a.com/2.png"],
            ["id": "a", "image": "https://a.com/1.png"],
            ["id": "c", "image": "https://a.com/3.png"]
        ])

        XCTAssertEqual(merged.map { $0["id"] as? String }, ["a", "b", "c"])
    }

    func testMergeHandlesMissingID() {
        let merged = HomeViewModel.mergeBanners([
            ["image": "https://a.com/1.png"],
            ["image": "https://a.com/2.png"]
        ])

        XCTAssertEqual(merged.count, 2, "缺 id 的轮播不能被误判成同一条")
    }

    func testMergeEmpty() {
        XCTAssertTrue(HomeViewModel.mergeBanners([]).isEmpty)
    }

    // MARK: - 频道筛选参数

    func testFilterParametersMatchAndroid() {
        XCTAssertEqual(HomeFilter.follow.parameters, ["status": "1"])
        XCTAssertEqual(HomeFilter.recommend.parameters, ["type": "1"])
        XCTAssertEqual(HomeFilter.party(roomTypeId: "2").parameters, ["directTypeId": "2"])
        XCTAssertEqual(HomeFilter.tag(id: "7").parameters, ["directTagsId": "7"])
    }

    func testChannelsFromTagsSkipsFixedIDsAndMissingTitle() {
        let list = HomeChannel.fromTags([
            ["id": "7", "tagsTitle": "聊天"],
            ["id": "-1", "tagsTitle": "重复的推荐"],
            ["id": "8"],
            ["id": "9", "tagsTitle": "颜值"],
            ["id": "7", "tagsTitle": "重复的聊天"]
        ])

        XCTAssertEqual(list.map(\.title), ["聊天", "颜值"])
        XCTAssertEqual(list.map(\.filter), [.tag(id: "7"), .tag(id: "9")])
    }

    func testFixedChannelsOrder() {
        XCTAssertEqual(HomeChannel.fixed.map(\.title), ["关注", "推荐", "派对"])
    }
}
