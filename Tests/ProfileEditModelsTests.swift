import XCTest
@testable import JuxiuLive

/// 资料编辑模型 / 校验 / 保存参数测试。
final class ProfileEditModelsTests: XCTestCase {

    private func info(_ extra: [String: Any] = [:]) -> ProfileEditInfo {
        var raw: [String: Any] = [
            "id": "u1",
            "nickname": "小明",
            "avatar": "https://example.com/a.jpg",
            "signature": "你好",
            "stature": "180",
            "weight": "70",
            "speciality": "唱歌",
            "interestTagIds": "1,2",
            "interestTagNames": "音乐,运动",
            "voiceUrl": "https://example.com/v.m4a",
            "voiceDuration": 5,
            "imageList": [
                ["id": "img1", "image": "https://example.com/1.jpg"],
                ["id": "img2", "image": "https://example.com/2.jpg"]
            ]
        ]
        extra.forEach { raw[$0.key] = $0.value }
        return ProfileEditInfo(JSONObject(raw))
    }

    func testParseFlatInfo() {
        let info = info()

        XCTAssertEqual(info.userId, "u1")
        XCTAssertEqual(info.nickname, "小明")
        XCTAssertEqual(info.avatar, "https://example.com/a.jpg")
        XCTAssertEqual(info.signature, "你好")
        XCTAssertEqual(info.stature, "180")
        XCTAssertEqual(info.weight, "70")
        XCTAssertEqual(info.speciality, "唱歌")
        XCTAssertEqual(info.interestTagIdList, ["1", "2"])
        XCTAssertEqual(info.voiceUrl, "https://example.com/v.m4a")
        XCTAssertEqual(info.voiceDuration, 5)
        XCTAssertEqual(info.imageList.count, 2)
        XCTAssertEqual(info.imageList.first?.id, "img1")
    }

    func testParseNestedInfo() {
        let raw = JSONObject([
            "userVO": [
                "id": "u2",
                "nickname": "嵌套用户"
            ],
            "userExtend": [
                "voiceUrl": "https://example.com/v2.m4a"
            ]
        ])
        let info = ProfileEditInfo(raw)

        XCTAssertEqual(info.userId, "u2")
        XCTAssertEqual(info.nickname, "嵌套用户")
        XCTAssertEqual(info.voiceUrl, "https://example.com/v2.m4a")
    }

    func testSaveParameters() {
        let params = ProfileEditInfo.saveParameters(
            nickname: " 小明 ",
            avatar: "",
            signature: "   ",
            stature: "  ",
            weight: "70",
            speciality: "唱歌",
            interestTagIds: ["1", " ", "2"]
        )

        XCTAssertEqual(params["nickname"], "小明")
        XCTAssertNil(params["avatar"], "空头像不提交，避免后端忽略却误以为能清空")
        XCTAssertNil(params["signature"])
        XCTAssertNil(params["stature"])
        XCTAssertEqual(params["weight"], "70")
        XCTAssertEqual(params["speciality"], "唱歌")
        XCTAssertEqual(params["interestTagIds"], "1,2")
    }

    func testNoEmptyParameters() {
        let params = ProfileEditInfo.saveParameters(
            nickname: "   ",
            avatar: "",
            signature: "",
            stature: "",
            weight: "",
            speciality: "",
            interestTagIds: []
        )
        XCTAssertTrue(params.isEmpty)
    }

    func testNicknameValidation() {
        XCTAssertEqual(ProfileEditValidator.nicknameError(""), .nicknameEmpty)
        XCTAssertEqual(ProfileEditValidator.nicknameError("   "), .nicknameEmpty)
        XCTAssertEqual(ProfileEditValidator.nicknameError("a"), .nicknameLength)
        XCTAssertNil(ProfileEditValidator.nicknameError("ab"))
        XCTAssertNil(ProfileEditValidator.nicknameError(String(repeating: "a", count: 10)))
        XCTAssertEqual(ProfileEditValidator.nicknameError(String(repeating: "a", count: 11)),
                       .nicknameLength)
    }

    func testSignatureValidation() {
        XCTAssertEqual(ProfileEditValidator.signatureError(""), .signatureEmpty)
        XCTAssertNil(ProfileEditValidator.signatureError(String(repeating: "签", count: 60)))
        XCTAssertEqual(ProfileEditValidator.signatureError(String(repeating: "签", count: 61)),
                       .signatureTooLong)
    }

    func testTagOptionParsing() {
        let backend = ProfileEditTagOption(JSONObject(["id": "1", "tagName": "音乐"]))
        XCTAssertEqual(backend.id, "1")
        XCTAssertEqual(backend.displayName, "音乐")

        let android = ProfileEditTagOption(JSONObject(["value": "2", "title": "运动"]))
        XCTAssertEqual(android.id, "2")
        XCTAssertEqual(android.displayName, "运动")
    }
}
