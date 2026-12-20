import XCTest
@testable import JuxiuLive

/// 深链路由的测试。
///
/// 这段逻辑在 Android 里散在 `HomeListAdapter`、`DressHomeAdapter`、
/// `SystemMessageActivity` 三处,而且三处 case 不完全一致。
/// 收敛成一个函数后,用测试把行为固定下来。
final class DeepLinkRouterTests: XCTestCase {

    // MARK: - skipType 2:H5

    func testSkipType2OpensWeb() {
        let link = DeepLinkRouter.resolve(skipType: 2, content: "https://example.com/act")
        XCTAssertEqual(link, .web(URL(string: "https://example.com/act")!))
    }

    func testSkipType2WithoutContentReturnsNone() {
        XCTAssertEqual(DeepLinkRouter.resolve(skipType: 2, content: nil), .none)
        XCTAssertEqual(DeepLinkRouter.resolve(skipType: 2, content: "  "), .none)
    }

    func testSchemeLessURLIsUpgradedToHTTPS() {
        let link = DeepLinkRouter.resolve(skipType: 2, content: "example.com/act")
        XCTAssertEqual(link, .web(URL(string: "https://example.com/act")!))
    }

    func testProtocolRelativeURLIsUpgraded() {
        let link = DeepLinkRouter.resolve(skipType: 2, content: "//example.com/act")
        XCTAssertEqual(link, .web(URL(string: "https://example.com/act")!))
    }

    // MARK: - skipType 3:scheme 或 H5

    func testSkipType3SchemeToRanking() {
        XCTAssertEqual(DeepLinkRouter.resolve(skipType: 3, business: "hzyy://rank"), .ranking)
    }

    func testSkipType3SchemeToFamily() {
        XCTAssertEqual(DeepLinkRouter.resolve(skipType: 3, business: "hzyy://family"), .family)
    }

    func testSkipType3SchemeToRoom() {
        XCTAssertEqual(DeepLinkRouter.resolve(skipType: 3, business: "hzyy://room?roomId=888"),
                       .room(roomId: "888"))
    }

    func testSkipType3NonSchemeFallsBackToWeb() {
        let link = DeepLinkRouter.resolve(skipType: 3, business: "https://example.com/biz")
        XCTAssertEqual(link, .web(URL(string: "https://example.com/biz")!))
    }

    func testSkipType3UnknownSchemeFallsBackToWeb() {
        // 不认识的 scheme 不该被当成内部路由,应退回浏览器打开
        let link = DeepLinkRouter.resolve(skipType: 3, business: "weixin://dl/business")
        XCTAssertEqual(link, .web(URL(string: "weixin://dl/business")!))
    }

    // MARK: - 其它 skipType

    func testSkipType1OpensRoom() {
        XCTAssertEqual(DeepLinkRouter.resolve(skipType: 1, resourceId: "12345"), .room(roomId: "12345"))
    }

    func testSkipType1WithoutResourceReturnsNone() {
        XCTAssertEqual(DeepLinkRouter.resolve(skipType: 1, resourceId: nil), .none)
    }

    func testSkipType4DoesNothing() {
        XCTAssertEqual(DeepLinkRouter.resolve(skipType: 4, content: "https://example.com"), .none,
                       "skipType 4 是后端约定的占位,不应跳转")
    }

    func testSkipType5RefreshesFamily() {
        XCTAssertEqual(DeepLinkRouter.resolve(skipType: 5), .refresh(section: "family"))
    }

    func testRankingSkipType() {
        XCTAssertEqual(DeepLinkRouter.resolve(skipType: DeepLinkRouter.rankingSkipType), .ranking)
    }

    func testNilSkipTypeReturnsNone() {
        XCTAssertEqual(DeepLinkRouter.resolve(skipType: nil), .none)
    }

    func testUnknownSkipTypeReturnsNone() {
        XCTAssertEqual(DeepLinkRouter.resolve(skipType: 999, resourceId: "1"), .none)
    }

    // MARK: - scheme 解析

    func testResolveSchemeCaseInsensitive() {
        XCTAssertEqual(DeepLinkRouter.resolveScheme("HZYY://RANK"), .ranking)
    }

    func testResolveSchemeWithPath() {
        XCTAssertEqual(DeepLinkRouter.resolveScheme("juxiulive://rank/"), .ranking)
    }

    func testResolveSchemeRejectsForeignScheme() {
        XCTAssertNil(DeepLinkRouter.resolveScheme("https://example.com"),
                     "http(s) 不是内部 scheme")
    }

    func testResolveSchemeUnknownTargetReturnsNil() {
        XCTAssertNil(DeepLinkRouter.resolveScheme("hzyy://unknown-page"))
    }
}
