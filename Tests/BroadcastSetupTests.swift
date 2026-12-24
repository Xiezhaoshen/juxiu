import XCTest
@testable import JuxiuLive

/// 开播/建房参数测试。
final class LivePublishTests: XCTestCase {

    func testReleaseParametersContainRequiredFields() {
        let params = LivePublishService.releaseParameters(
            title: "测试房间",
            kind: .audio,
            tagsId: "9",
            image: "https://cdn.example.com/cover.jpg",
            showId: "12345678",
            password: "abcd"
        )

        XCTAssertEqual(params["directTypeId"], "2")
        XCTAssertEqual(params["title"], "测试房间")
        XCTAssertEqual(params["image"], "https://cdn.example.com/cover.jpg",
                       "release 的 image 是线上必填项")
        XCTAssertEqual(params["directTagsId"], "9")
        XCTAssertEqual(params["directShowId"], "12345678")
        XCTAssertEqual(params["directPassword"], "abcd")
    }

    func testReleaseParametersOmitEmptyOptionalFields() {
        let params = LivePublishService.releaseParameters(
            title: "测试房间",
            kind: .live,
            tagsId: nil,
            image: "https://cdn.example.com/cover.jpg",
            showId: "",
            password: ""
        )

        XCTAssertEqual(params["directTypeId"], "1")
        XCTAssertNil(params["directTagsId"])
        XCTAssertNil(params["directShowId"])
        XCTAssertNil(params["directPassword"])
    }
}
