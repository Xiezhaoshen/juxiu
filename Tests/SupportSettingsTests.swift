import XCTest
@testable import JuxiuLive

/// 客服 / 帮助 / 反馈 / 隐私 / 黑名单的模型与表单校验测试。
///
/// 这些模型直接对后端真实返回字段做映射,不依赖网络,便于在 Windows 上
/// 用文本检查之外再保留一层行为约束。
final class SupportSettingsTests: XCTestCase {

    // MARK: - 帮助

    func testHelpItemMapping() {
        let item = SupportHelpItem(JSONObject([
            "id": "h1",
            "title": "如何充值",
            "content": "<p>充值说明</p>",
            "image": "help/charge.png"
        ]))
        XCTAssertEqual(item.id, "h1")
        XCTAssertEqual(item.title, "如何充值")
        XCTAssertEqual(item.content, "<p>充值说明</p>")
        XCTAssertEqual(item.image, "help/charge.png")
    }

    func testHelpItemDefaults() {
        let item = SupportHelpItem(JSONObject([:]))
        XCTAssertEqual(item.title, "帮助", "缺标题时不能显示空白")
        XCTAssertEqual(item.content, "")
        XCTAssertNil(item.image)
    }

    // MARK: - 反馈类型

    func testFeedbackTypeMapping() {
        let option = FeedbackTypeOption(JSONObject(["id": "t1", "name": "产品建议", "sort": 3]))
        XCTAssertEqual(option.id, "t1")
        XCTAssertEqual(option.name, "产品建议")
    }

    func testFeedbackTypeFallbackName() {
        let option = FeedbackTypeOption(JSONObject(["id": "t2"]))
        XCTAssertEqual(option.name, "其他")
    }

    // MARK: - 反馈记录

    func testFeedbackRecordMapping() {
        let record = FeedbackRecord(JSONObject([
            "id": "f1",
            "content": "充值没到账",
            "typeName": "充值问题",
            "contactWay": "13800000000",
            "createTime": "2024-01-02 03:04:05",
            "handleFlag": "1",
            "handleContent": "已补发",
            "image": "a.jpg, b.jpg,,"
        ]))
        XCTAssertEqual(record.content, "充值没到账")
        XCTAssertEqual(record.typeName, "充值问题")
        XCTAssertEqual(record.contactWay, "13800000000")
        XCTAssertTrue(record.hasReply)
        XCTAssertEqual(record.imageURLs, ["a.jpg", "b.jpg"])
    }

    func testFeedbackRecordOldFieldNames() {
        let record = FeedbackRecord(JSONObject([
            "feedbackType": "建议",
            "handleFlag": 0,
            "imgUrl": "only.png"
        ]))
        XCTAssertEqual(record.typeName, "建议", "兼容 Android 旧字段 feedbackType")
        XCTAssertFalse(record.hasReply)
        XCTAssertEqual(record.imageURLs, ["only.png"])
    }

    // MARK: - 黑名单

    func testBlacklistUserMapping() {
        let user = BlacklistUser(JSONObject([
            "userId": "u1",
            "nickname": "小明",
            "avatar": "avatar.png",
            "sex": 2,
            "showId": "888"
        ]))
        XCTAssertEqual(user.userId, "u1")
        XCTAssertEqual(user.displayId, "ID:888")
        XCTAssertEqual(user.genderSymbol, "♀")
    }

    func testBlacklistDisplayIdFallsBackToUserId() {
        let user = BlacklistUser(JSONObject(["userId": "u2", "nickname": "小红"]))
        XCTAssertEqual(user.displayId, "ID:u2")
        XCTAssertEqual(user.genderSymbol, "♂")
    }

    // MARK: - 联系我们

    func testContactInfoMapping() {
        let info = ContactInfo(JSONObject([
            "website": "https://example.com",
            "email": "a@example.com",
            "addr": "某市某路",
            "platformPhone": "400-000-0000",
            "platformWx": "kf_wechat",
            "workingHours": "9:00-18:00"
        ]))
        XCTAssertEqual(info.website, "https://example.com")
        XCTAssertEqual(info.phone, "400-000-0000")
        XCTAssertEqual(info.wx, "kf_wechat")
        XCTAssertEqual(info.workingHours, "9:00-18:00")
        XCTAssertTrue(info.hasAnyValue)
    }

    func testContactInfoEmpty() {
        let info = ContactInfo(JSONObject([:]))
        XCTAssertFalse(info.hasAnyValue)
        XCTAssertEqual(info.phone, "")
    }

    func testCustomerServiceAccountMapping() {
        let account = CustomerServiceAccount(JSONObject([
            "configValue": "kf_001",
            "title": "在线客服",
            "configName": "platformKf"
        ]))
        XCTAssertEqual(account?.accountId, "kf_001")
        XCTAssertEqual(account?.title, "在线客服")
    }

    func testCustomerServiceAccountRequiresValue() {
        XCTAssertNil(CustomerServiceAccount(JSONObject(["configValue": ""])))
        XCTAssertNil(CustomerServiceAccount(JSONObject([:])))
    }

    // MARK: - 隐私

    func testPrivacyPowerMapping() {
        let power = PrivacyPower(JSONObject([
            "isShowCloseChat": 1,
            "isCloseChat": 1,
            "isSite": 0,
            "isShieldEffects": 1,
            "isShieldGiftEffects": 0,
            "isShieldEnterEffects": 1,
            "isShieldWholeStation": 0
        ]))
        XCTAssertTrue(power.showsPrivateChatSwitch)
        XCTAssertTrue(power.closeChat)
        XCTAssertFalse(power.siteVisible)
        XCTAssertTrue(power.shieldsAllEffects)
        XCTAssertFalse(power.shieldsGiftEffects)
        XCTAssertTrue(power.shieldsEnterEffects)
        XCTAssertFalse(power.shieldsWholeStation)
    }

    func testPrivacyFieldRawValuesMatchBackendDTO() {
        XCTAssertEqual(PrivacyPower.Field.closeChat.rawValue, "isCloseChat")
        XCTAssertEqual(PrivacyPower.Field.site.rawValue, "isSite")
        XCTAssertEqual(PrivacyPower.Field.shieldAllEffects.rawValue, "isShieldEffects")
        XCTAssertEqual(PrivacyPower.Field.shieldGiftEffects.rawValue, "isShieldGiftEffects")
        XCTAssertEqual(PrivacyPower.Field.shieldEnterEffects.rawValue, "isShieldEnterEffects")
        XCTAssertEqual(PrivacyPower.Field.shieldWholeStation.rawValue, "isShieldWholeStation")
    }

    // MARK: - 反馈表单

    func testFeedbackFormRequiresTypeAndContent() {
        var draft = FeedbackForm.Draft()
        XCTAssertEqual(FeedbackForm.validate(draft), FeedbackForm.Problem.typeMissing)

        draft.typeId = "t1"
        XCTAssertEqual(FeedbackForm.validate(draft), FeedbackForm.Problem.contentEmpty)

        draft.content = "   "
        XCTAssertEqual(FeedbackForm.validate(draft), FeedbackForm.Problem.contentEmpty)
    }

    func testFeedbackFormLimits() {
        var draft = FeedbackForm.Draft(
            typeId: "t1",
            content: String(repeating: "a", count: FeedbackForm.contentMax + 1),
            imageURLs: []
        )
        XCTAssertEqual(FeedbackForm.validate(draft),
                       FeedbackForm.Problem.contentTooLong(max: FeedbackForm.contentMax))

        draft.content = "正常内容"
        draft.imageURLs = Array(repeating: "x.jpg", count: FeedbackForm.imageMax + 1)
        XCTAssertEqual(FeedbackForm.validate(draft),
                       FeedbackForm.Problem.imagesTooMany(max: FeedbackForm.imageMax))

        draft.imageURLs = Array(repeating: "x.jpg", count: FeedbackForm.imageMax)
        XCTAssertNil(FeedbackForm.validate(draft))
    }

    func testFeedbackFormParametersOnlyContainBackendFields() {
        let draft = FeedbackForm.Draft(
            typeId: " t1 ",
            content: " 内容 ",
            imageURLs: [" a.jpg ", "", "b.jpg"]
        )
        let params = FeedbackForm.parameters(draft)
        XCTAssertEqual(params["type"], "t1")
        XCTAssertEqual(params["content"], "内容")
        XCTAssertEqual(params["image"], "a.jpg,b.jpg")
        XCTAssertNil(params["contact"], "后端 FeedbackDTO 不接收 contact,不能假装发送")
        XCTAssertEqual(Set(params.keys), Set(["type", "content", "image"]))
    }

    func testFeedbackFormOmitsEmptyImage() {
        let params = FeedbackForm.parameters(
            FeedbackForm.Draft(typeId: "t1", content: "内容", imageURLs: [])
        )
        XCTAssertNil(params["image"])
    }
}
