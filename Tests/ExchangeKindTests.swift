import XCTest
@testable import JuxiuLive

final class ExchangeKindTests: XCTestCase {

    func testExchangeKindRoutesAndBalances() {
        XCTAssertEqual(ExchangeKind.diamond.path, "bill/integralBill/goldExchange")
        XCTAssertEqual(ExchangeKind.starDiamond.path, "bill/integralBill/goldExchangeTwo")
        XCTAssertEqual(ExchangeKind.diamond.balanceKey, "diamondNum")
        XCTAssertEqual(ExchangeKind.starDiamond.balanceKey, "beDiamondNum")
        XCTAssertEqual(ExchangeKind.diamond.unitName, "钻石")
        XCTAssertEqual(ExchangeKind.starDiamond.unitName, "星钻")
        XCTAssertEqual(ExchangeKind.diamond.title, "钻石兑换")
        XCTAssertEqual(ExchangeKind.starDiamond.title, "星钻兑换")
        XCTAssertEqual(ExchangeKind.allCases, [.diamond, .starDiamond])
    }
}
