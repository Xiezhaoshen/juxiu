import XCTest
@testable import JuxiuLive

/// 公会消息 / 平台教学 / 设置扩展的模型与参数测试。
///
/// 这些测试不联网,锁住的是容易写错的约定:
/// 公会邀请用 `unionId`,入会和解约审批用 `id`;平台教学配置只接受
/// http/https;手机验证码修改密码的字段与安卓一致。
final class MessageSettingsExtrasTests: XCTestCase {

    // MARK: - 接口路径对照

    func testExtensionPathsMatchExistingBackendPaths() {
        XCTAssertEqual(API.MessageExtras.systemList, API.Message.systemList)
        XCTAssertEqual(API.MessageExtras.joinInviteHandle, "union/unionUser/joinUnionInvite")
        XCTAssertEqual(API.SettingsExtras.changePwd, API.Account.changePwd)
        XCTAssertEqual(API.SettingsExtras.checkSmsCode, API.Account.checkSmsCode)
        XCTAssertEqual(API.SettingsExtras.lastVersion, "app/version/queryLastVersion")
        XCTAssertEqual(API.Teaching.config, API.Config.query)
    }

    // MARK: - 公会消息字段

    private func guildItem(_ dict: [String: Any]) -> GuildMessageItem {
        GuildMessageItem(JSONObject(dict))
    }

    func testGuildMessageMapping() {
        let item = guildItem([
            "id": "m1",
            "title": "公会邀请",
            "subtitle": "会长邀请你加入公会",
            "content": "<p>正文</p>",
            "createTime": "2026-12-20 11:00:00",
            "imgUrl": "https://example.com/cover.png",
            "skipType": 1,
            "resourceId": "union-1",
            "skipResourceId": "apply-1",
            "applyStatus": 0
        ])

        XCTAssertEqual(item.id, "m1")
        XCTAssertEqual(item.title, "公会邀请")
        XCTAssertEqual(item.subtitle, "会长邀请你加入公会")
        XCTAssertEqual(item.content, "<p>正文</p>")
        XCTAssertEqual(item.time, "2026-12-20 11:00:00")
        XCTAssertEqual(item.imageURL?.absoluteString, "https://example.com/cover.png")
        XCTAssertTrue(item.isGuildMessage)
        XCTAssertEqual(item.resourceId, "union-1")
        XCTAssertEqual(item.skipResourceId, "apply-1")
        XCTAssertEqual(item.applyStatus, 0)
    }

    func testGuildMessageContentFallsBackToSubtitle() {
        let item = guildItem(["title": "通知", "subtitle": "只有副标题"])
        XCTAssertEqual(item.content, "只有副标题")
    }

    // MARK: - 公会审批动作

    func testGuildInviteUsesUnionId() {
        let item = guildItem([
            "title": "公会邀请",
            "skipType": 1,
            "resourceId": "union-1",
            "skipResourceId": "apply-1",
            "applyStatus": 0
        ])

        XCTAssertEqual(item.actionKind, GuildMessageItem.ActionKind.joinInvite)
        XCTAssertTrue(item.isActionable)
        XCTAssertEqual(item.actionPrompt, "是否同意该公会邀请？")

        let request = GuildMessageService.handleRequest(for: item, approval: .approve)
        XCTAssertEqual(request?.path, API.MessageExtras.joinInviteHandle)
        XCTAssertEqual(request?.parameters["unionId"], "union-1")
        XCTAssertEqual(request?.parameters["status"], "1")
        XCTAssertNil(request?.parameters["id"], "邀请接口要 unionId,不能传申请记录 id")
    }

    func testJoinRequestUsesSkipResourceId() {
        let item = guildItem([
            "title": "新的入会申请",
            "skipType": 1,
            "resourceId": "union-1",
            "skipResourceId": "apply-2",
            "applyStatus": 0
        ])

        XCTAssertEqual(item.actionKind, GuildMessageItem.ActionKind.joinRequest)
        XCTAssertEqual(item.actionPrompt, "是否同意该入会申请？")

        let request = GuildMessageService.handleRequest(for: item, approval: .reject)
        XCTAssertEqual(request?.path, API.Guild.handleJoin)
        XCTAssertEqual(request?.parameters["id"], "apply-2")
        XCTAssertEqual(request?.parameters["status"], "2")
        XCTAssertNil(request?.parameters["unionId"])
    }

    func testExitRequestUsesExitHandle() {
        let item = guildItem([
            "title": "解约申请",
            "skipType": 1,
            "skipResourceId": "exit-3"
        ])

        XCTAssertEqual(item.actionKind, GuildMessageItem.ActionKind.exitRequest)
        XCTAssertEqual(item.actionPrompt, "是否同意该解约申请？")

        let request = GuildMessageService.handleRequest(for: item, approval: .approve)
        XCTAssertEqual(request?.path, API.Guild.handleExit)
        XCTAssertEqual(request?.parameters["id"], "exit-3")
        XCTAssertEqual(request?.parameters["status"], "1")
    }

    func testHandledMessagesDoNotOfferActions() {
        let approved = guildItem([
            "title": "公会审核通过",
            "skipType": 1,
            "skipResourceId": "apply-1",
            "applyStatus": 1
        ])
        XCTAssertNil(approved.actionKind)
        XCTAssertFalse(approved.isActionable)
        XCTAssertEqual(approved.statusText, "已同意")
        XCTAssertNil(GuildMessageService.handleRequest(for: approved, approval: .approve))

        let rejected = guildItem([
            "title": "公会审核未通过",
            "skipType": 1,
            "skipResourceId": "apply-1",
            "applyStatus": 2
        ])
        XCTAssertNil(rejected.actionKind)
        XCTAssertEqual(rejected.statusText, "已拒绝")

        let cancelled = guildItem([
            "title": "已解除合作",
            "skipType": 1
        ])
        XCTAssertNil(cancelled.actionKind)
        XCTAssertEqual(cancelled.statusText, "已解除")
    }

    func testAppliedStatusBlocksRepeatAction() {
        let item = guildItem([
            "title": "新的入会申请",
            "skipType": 1,
            "skipResourceId": "apply-1",
            "applyStatus": 2
        ])
        XCTAssertEqual(item.actionKind, GuildMessageItem.ActionKind.joinRequest)
        XCTAssertFalse(item.isActionable)
        XCTAssertEqual(item.statusText, "已拒绝")
        XCTAssertNil(GuildMessageService.handleRequest(for: item, approval: .approve))
    }

    func testSystemMessageNeverOffersGuildAction() {
        let item = guildItem([
            "title": "新的入会申请",
            "skipType": 0,
            "skipResourceId": "apply-1",
            "applyStatus": 0
        ])
        XCTAssertFalse(item.isGuildMessage)
        XCTAssertNil(item.actionKind)
        XCTAssertFalse(item.isActionable)
        XCTAssertNil(item.statusText)
    }

    func testMissingResourceIdRejectsRequest() {
        let invite = guildItem(["title": "公会邀请", "skipType": 1, "applyStatus": 0])
        XCTAssertNil(GuildMessageService.handleRequest(for: invite, approval: .approve))

        let apply = guildItem(["title": "新的入会申请", "skipType": 1, "applyStatus": 0])
        XCTAssertNil(GuildMessageService.handleRequest(for: apply, approval: .approve))
    }

    // MARK: - 平台教学

    func testPlatformTeachingConfigParsesBackendFields() {
        let config = PlatformTeachingConfig(JSONObject([
            "configGroup": "protocol",
            "configName": "teachPlatform",
            "configValue": "https://example.com/teach",
            "title": "平台教学"
        ]))

        XCTAssertEqual(config?.url.absoluteString, "https://example.com/teach")
        XCTAssertEqual(config?.title, "平台教学")
    }

    func testPlatformTeachingConfigDefaultsTitle() {
        let config = PlatformTeachingConfig(JSONObject([
            "configValue": "https://example.com/teach"
        ]))
        XCTAssertEqual(config?.title, "平台教学")
    }

    func testPlatformTeachingRejectsInvalidValues() {
        XCTAssertNil(PlatformTeachingConfig(JSONObject([:])))
        XCTAssertNil(PlatformTeachingConfig(JSONObject(["configValue": ""])))
        XCTAssertNil(PlatformTeachingConfig(JSONObject(["configValue": "teach/index.html"])))
        XCTAssertNil(PlatformTeachingConfig(JSONObject(["configValue": "ftp://example.com/teach"])))
    }

    // MARK: - 设置：手机验证码修改密码

    func testPhonePasswordChangeFormValidation() {
        XCTAssertEqual(
            PhonePasswordChangeForm.validate(
                mobile: "123", code: "", newPassword: "", confirmPassword: ""
            ),
            PhonePasswordChangeForm.Problem.mobileInvalid
        )
        XCTAssertEqual(
            PhonePasswordChangeForm.validate(
                mobile: "13800000000", code: " ", newPassword: "", confirmPassword: ""
            ),
            PhonePasswordChangeForm.Problem.codeEmpty
        )
        XCTAssertEqual(
            PhonePasswordChangeForm.validate(
                mobile: "13800000000", code: "123456", newPassword: "", confirmPassword: ""
            ),
            PhonePasswordChangeForm.Problem.password(.empty)
        )
        XCTAssertEqual(
            PhonePasswordChangeForm.validate(
                mobile: "13800000000", code: "123456", newPassword: "abcdef", confirmPassword: "abcdeg"
            ),
            PhonePasswordChangeForm.Problem.password(.mismatch)
        )
        XCTAssertNil(
            PhonePasswordChangeForm.validate(
                mobile: " 13800000000 ", code: " 123456 ", newPassword: "abcdef", confirmPassword: "abcdef"
            )
        )
    }

    // MARK: - 设置：检查更新

    func testAppVersionInfo() {
        let info = AppVersionInfo(JSONObject([
            "name": "2.0.0",
            "version": 20,
            "content": "修复问题",
            "musted": 1,
            "url": "https://apps.apple.com/app/id123456"
        ]))

        XCTAssertEqual(info.name, "2.0.0")
        XCTAssertEqual(info.version, 20)
        XCTAssertEqual(info.content, "修复问题")
        XCTAssertTrue(info.isForced)
        XCTAssertEqual(info.updateURL?.absoluteString, "https://apps.apple.com/app/id123456")
        XCTAssertTrue(info.isNewer(thanBuild: "19"))
        XCTAssertFalse(info.isNewer(thanBuild: "20"))
        XCTAssertFalse(info.isNewer(thanBuild: "not-a-number"))
    }

    func testAppVersionInfoInvalidURL() {
        let info = AppVersionInfo(JSONObject([
            "name": "2.0.0",
            "version": 20,
            "url": "javascript:alert(1)"
        ]))
        XCTAssertNil(info.updateURL)
    }
}
