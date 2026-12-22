import XCTest
@testable import JuxiuLive

final class ExchangeModelsTests: XCTestCase {

    func testOptionParsing() {
        let option = ExchangeOption(JSONObject([
            "id": "m1",
            "money": 1000,
            "price": 100
        ]))
        XCTAssertEqual(option.money, 1000)
        XCTAssertEqual(option.price, 100)
        XCTAssertEqual(option.receiveText, "1000 星币")
        XCTAssertEqual(option.costText, "100 星钻")
    }

    func testAmountValidation() {
        XCTAssertEqual(ExchangeFormValidator.validate("", available: 500), .amountRequired)
        XCTAssertEqual(ExchangeFormValidator.validate("abc", available: 500), .invalidAmount)
        XCTAssertEqual(ExchangeFormValidator.validate("10.5", available: 500), .invalidAmount)
        XCTAssertEqual(ExchangeFormValidator.validate("99", available: 500), .belowMinimum(100))
        XCTAssertNil(ExchangeFormValidator.validate("100", available: 500))
        XCTAssertEqual(ExchangeFormValidator.validate("501", available: 500), .exceedsBalance(500))
        XCTAssertNil(ExchangeFormValidator.validate("500", available: 500))
    }

    func testOptionValidation() {
        let option = ExchangeOption(id: "a", money: 1000, price: 100)
        XCTAssertNil(ExchangeFormValidator.validate(option: option, available: 100))
        XCTAssertEqual(ExchangeFormValidator.validate(option: option, available: 99),
                       .exceedsBalance(99))
        XCTAssertEqual(ExchangeFormValidator.validate(option: ExchangeOption(id: "b", money: 0, price: 0),
                                                      available: 100),
                       .invalidAmount)
    }

    func testFormatter() {
        XCTAssertEqual(ExchangeFormatter.number(100), "100")
        XCTAssertEqual(ExchangeFormatter.number(10.5), "10.50")
    }
}
