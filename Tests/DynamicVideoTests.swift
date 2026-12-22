import XCTest
@testable import JuxiuLive

final class DynamicVideoTests: XCTestCase {

    func testVideoOnlyIsValid() {
        var draft = DynamicComposeValidator.Draft(content: "视频")
        draft.videoURL = "https://example.com/a.mp4"
        draft.imageURLs = []
        XCTAssertNil(DynamicComposeValidator.validate(draft))
    }

    func testVideoAndImagesRejected() {
        var draft = DynamicComposeValidator.Draft(content: "视频")
        draft.videoURL = "https://example.com/a.mp4"
        draft.imageURLs = ["https://example.com/a.jpg"]
        XCTAssertEqual(DynamicComposeValidator.validate(draft), .videoAndImages)
    }

    func testLocationRequiresCoordinates() {
        var draft = DynamicComposeValidator.Draft(content: "视频")
        draft.videoURL = "https://example.com/a.mp4"
        draft.isPosition = true
        XCTAssertEqual(DynamicComposeValidator.validate(draft), .locationMissing)

        draft.latitude = "23.1"
        draft.longitude = "113.2"
        draft.cityName = "广州"
        XCTAssertNil(DynamicComposeValidator.validate(draft))
    }

    func testVideoParameters() {
        var draft = DynamicComposeValidator.Draft(content: "视频")
        draft.videoURL = "https://example.com/a.mp4"
        draft.isPosition = true
        draft.latitude = "23.1"
        draft.longitude = "113.2"
        draft.provinceName = "广东"
        draft.cityName = "广州"
        draft.countyName = "天河"
        draft.detailedAddress = "体育西路"
        let params = DynamicComposeValidator.parameters(draft)
        XCTAssertEqual(params["type"], "2")
        XCTAssertEqual(params["video"], "https://example.com/a.mp4")
        XCTAssertEqual(params["isPosition"], "1")
        XCTAssertEqual(params["dimensionality"], "23.1")
        XCTAssertEqual(params["longitude"], "113.2")
        XCTAssertEqual(params["cityName"], "广州")
    }

    func testDynamicPostVideoAndLocation() {
        let post = DynamicPost(JSONObject([
            "id": "d1",
            "content": "视频动态",
            "type": 2,
            "video": "https://example.com/a.mp4",
            "cityName": "广州",
            "countyName": "天河"
        ]))
        XCTAssertEqual(post.type, 2)
        XCTAssertEqual(post.videoURL, "https://example.com/a.mp4")
        XCTAssertEqual(post.locationName, "广州天河")
    }
}
