import XCTest
@testable import JuxiuLive

/// 提现模型 / 表单校验的纯逻辑测试。
final class WithdrawModelsTests: XCTestCase {

    // MARK: - 解析

    func testAccountParsing() {
        let account = WithdrawAccount(JSONObject([
            "diamondNum": 1234.5,
            "integralNum": 50,
            "zfbIsBind": 1,
            "wxIsBind": 0,
            "cardIsBind": 1,
            "zfbName": "张三",
            "aliAccountNo": "a@example.com"
        ]))

        XCTAssertEqual(account.diamondNum, 1234.5)
        XCTAssertTrue(account.zfbIsBind)
        XCTAssertFalse(account.wxIsBind)
        XCTAssertTrue(account.cardIsBind)
        XCTAssertEqual(account.boundAccount(.alipay), "a@example.com")
    }

    func testBankCardMasking() {
        let card = BankCard(JSONObject([
            "id": "c1",
            "cardRealName": "张三",
            "cardBankName": "中国工商银行",
            "cardBankNo": "6222021234567890123",
            "cardBankOpening": "广州分行",
            "userId": "u1"
        ]))

        XCTAssertEqual(card.maskedNumber, "**** **** **** 0123")
        XCTAssertEqual(card.displayTitle, "中国工商银行 **** **** **** 0123")
    }

    func testRecordStatusTexts() {
        func record(status: Int) -> WithdrawRecord {
            WithdrawRecord(JSONObject([
                "id": "w1",
                "money": 100,
                "realMoney": 99,
                "serviceChargeNum": 1,
                "integralNum": 10000,
                "status": status,
                "withdrawType": 3,
                "createTime": "2026-12-22 10:00:00"
            ]))
        }

        XCTAssertEqual(record(status: 0).statusText, "审核中")
        XCTAssertEqual(record(status: 1).statusText, "审核未通过")
        XCTAssertEqual(record(status: 2).statusText, "审核已通过")
        XCTAssertEqual(record(status: 2).methodTitle, "银行卡")
    }

    func testConfigMinDiamonds() {
        let config = WithdrawConfig(minMoney: 100, diamondsPerYuan: 10)
        XCTAssertEqual(config.minDiamonds, 1000)
        XCTAssertNil(WithdrawConfig(minMoney: 100).minDiamonds)
    }

    // MARK: - 表单校验

    func testAmountRequired() {
        XCTAssertEqual(
            WithdrawFormValidator.validateAmount("", availableDiamonds: 100, config: WithdrawConfig()),
            .amountRequired
        )
    }

    func testAmountInvalid() {
        XCTAssertEqual(
            WithdrawFormValidator.validateAmount("abc", availableDiamonds: 100, config: WithdrawConfig()),
            .invalidAmount
        )
        XCTAssertEqual(
            WithdrawFormValidator.validateAmount("-1", availableDiamonds: 100, config: WithdrawConfig()),
            .invalidAmount
        )
    }

    func testAmountExceedsBalance() {
        XCTAssertEqual(
            WithdrawFormValidator.validateAmount("101", availableDiamonds: 100, config: WithdrawConfig()),
            .exceedsBalance(100)
        )
        XCTAssertNil(
            WithdrawFormValidator.validateAmount("100", availableDiamonds: 100, config: WithdrawConfig())
        )
    }

    func testAmountBelowMinimum() {
        let config = WithdrawConfig(minMoney: 10, diamondsPerYuan: 10)
        XCTAssertEqual(
            WithdrawFormValidator.validateAmount("99", availableDiamonds: 1000, config: config),
            .belowMinimum(10)
        )
        XCTAssertNil(
            WithdrawFormValidator.validateAmount("100", availableDiamonds: 1000, config: config)
        )
    }

    func testMethodValidation() {
        let account = WithdrawAccount(JSONObject(["diamondNum": 100, "zfbIsBind": 0]))
        XCTAssertEqual(
            WithdrawFormValidator.validateMethod(nil, account: account, selectedBankId: nil),
            .methodRequired
        )
        XCTAssertEqual(
            WithdrawFormValidator.validateMethod(.alipay, account: account, selectedBankId: nil),
            .accountNotBound(.alipay)
        )
        XCTAssertEqual(
            WithdrawFormValidator.validateMethod(.bank, account: account, selectedBankId: nil),
            .accountNotBound(.bank)
        )

        let bound = WithdrawAccount(JSONObject(["cardIsBind": 1, "zfbIsBind": 1]))
        XCTAssertEqual(
            WithdrawFormValidator.validateMethod(.bank, account: bound, selectedBankId: ""),
            .bankCardRequired
        )
        XCTAssertNil(
            WithdrawFormValidator.validateMethod(.bank, account: bound, selectedBankId: "bank-1")
        )
    }

    // MARK: - 银行卡校验

    func testBankCardLuhn() {
        XCTAssertNil(BankCardValidator.validate("4111111111111111"))
        XCTAssertNil(BankCardValidator.validate("4111 1111 1111 1111"))
        XCTAssertNotNil(BankCardValidator.validate("4111111111111112"))
        XCTAssertNotNil(BankCardValidator.validate("411111111111111"))
        XCTAssertNotNil(BankCardValidator.validate("41111111111111ab"))
    }
}
