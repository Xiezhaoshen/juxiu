import XCTest
@testable import JuxiuLive

final class ReportTests: XCTestCase {

    func testReasonParsing() {
        let reason = ReportReason(JSONObject(["id": "r1", "name": "色情低俗"]))
        XCTAssertEqual(reason.id, "r1")
        XCTAssertEqual(reason.name, "色情低俗")
        XCTAssertEqual(ReportReason(JSONObject([:])).name, "其他")
    }

    func testValidation() {
        XCTAssertEqual(ReportValidator.validate(reasonId: nil, content: ""), "请选择举报原因")
        XCTAssertEqual(ReportValidator.validate(reasonId: "", content: ""), "请选择举报原因")
        XCTAssertNil(ReportValidator.validate(reasonId: "r1", content: ""))
        XCTAssertEqual(ReportValidator.validate(reasonId: "r1",
                                                content: String(repeating: "a", count: 301)),
                       "补充说明不能超过 300 字")
    }

    func testTargetTitles() {
        XCTAssertEqual(ReportTargetType.user.rawValue, 1)
        XCTAssertEqual(ReportTargetType.room.rawValue, 2)
        XCTAssertEqual(ReportTargetType.dynamic.rawValue, 3)
        XCTAssertEqual(ReportTargetType.chat.rawValue, 4)
    }
}
