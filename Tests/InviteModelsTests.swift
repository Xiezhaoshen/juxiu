import XCTest
@testable import JuxiuLive

final class InviteModelsTests: XCTestCase {

    func testAccountParsing() {
        let account = InviteAccount(JSONObject([
            "id": "u1",
            "nickname": "主播A",
            "avatar": "https://example.com/a.jpg",
            "inviteCode": "ABC123",
            "mobile": "13800138000",
            "showId": "10001",
            "inviteNum": 12,
            "dayInviteNum": 3,
            "inviteMoney": 88.5,
            "dayInviteMoney": 10
        ]))

        XCTAssertEqual(account.userId, "u1")
        XCTAssertEqual(account.nickname, "主播A")
        XCTAssertEqual(account.inviteCode, "ABC123")
        XCTAssertEqual(account.inviteNum, 12)
        XCTAssertEqual(account.dayInviteNum, 3)
        XCTAssertEqual(account.inviteMoney, 88.5)
        XCTAssertEqual(account.dayInviteMoney, 10)
    }

    func testShareURL() {
        let account = InviteAccount(JSONObject([
            "inviteCode": "ABC123",
            "mobile": "13800138000"
        ]))
        let url = account.shareURL(host: "https://example.com/")
        XCTAssertEqual(url?.absoluteString,
                       "https://example.com/share/h5/#/pages/register/index?code=13800138000&invite_code=ABC123")
        XCTAssertEqual(account.shareURL(host: "https://example.com")?.absoluteString,
                       "https://example.com/share/h5/#/pages/register/index?code=13800138000&invite_code=ABC123",
                       "host 末尾缺 / 时也要拼对")
    }

    func testUserAndIncomeRowMapping() {
        let user = InviteUserRow(JSONObject([
            "id": "r1",
            "userId": "u2",
            "userName": "小明",
            "userAvatar": "https://example.com/u.jpg",
            "userShowId": "20002",
            "userMobileEncrypt": "138****0000",
            "inviteMoney": 5.5,
            "createTime": "2026-12-22 10:00:00"
        ]))
        let userRow = user.recordRow
        XCTAssertEqual(userRow.userName, "小明")
        XCTAssertEqual(userRow.userMobile, "138****0000")
        XCTAssertEqual(userRow.amount, 5.5)

        let income = InviteIncomeRow(JSONObject([
            "id": "i1",
            "userId": "u3",
            "userName": "小红",
            "userShowId": "30003",
            "integralNum": 20,
            "message": "邀请奖励",
            "createTime": "2026-12-22 11:00:00"
        ]))
        let incomeRow = income.recordRow
        XCTAssertEqual(incomeRow.userName, "小红")
        XCTAssertEqual(incomeRow.amount, 20)
        XCTAssertEqual(income.message, "邀请奖励")
    }

    func testTimeTypes() {
        XCTAssertEqual(InviteTimeType.allCases.map(\.rawValue), [1, 2])
        XCTAssertEqual(InviteTimeType.today.title, "今日")
        XCTAssertEqual(InviteTimeType.total.title, "累计")
    }

    func testCodeValidation() {
        XCTAssertEqual(InviteCodeValidator.validate(""), "请输入邀请码")
        XCTAssertEqual(InviteCodeValidator.validate("ab"), "邀请码格式不正确")
        XCTAssertEqual(InviteCodeValidator.validate("ab cd"), "邀请码格式不正确")
        XCTAssertNil(InviteCodeValidator.validate("ABC123"))
        XCTAssertNil(InviteCodeValidator.validate(" 123456 "))
    }
}
