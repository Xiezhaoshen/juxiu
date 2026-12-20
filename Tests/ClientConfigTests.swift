import XCTest
@testable import JuxiuLive

/// 能力开关的测试。
///
/// 这组测试锁的是**安全默认值**:断网、后端未部署、接口返回垃圾时,
/// App 必须落到「最严格」的那一档,而不是意外露出违规能力。
/// 这类问题在真机上极难复现,只能靠测试守住。
final class ClientConfigTests: XCTestCase {

    // MARK: - 默认值

    func testDefaultsAreStrict() {
        let config = ClientConfig()

        XCTAssertFalse(config.isEnabled(.gameEnabled), "默认必须关闭概率玩法(5.3)")
        XCTAssertFalse(config.isEnabled(.lotteryEnabled), "默认必须关闭抽奖")
        XCTAssertFalse(config.isEnabled(.thirdPartyPay), "默认必须关闭第三方支付(3.1.1)")
        XCTAssertTrue(config.isEnabled(.iapEnabled), "默认必须开启内购,否则无法充值")
    }

    // MARK: - 覆盖

    func testServerValueOverridesDefault() {
        let config = ClientConfig(values: [
            "game_enabled": "1",
            "third_party_pay": "1"
        ])

        XCTAssertTrue(config.isEnabled(.gameEnabled))
        XCTAssertTrue(config.isEnabled(.thirdPartyPay))
        // 未覆盖的项保持默认
        XCTAssertTrue(config.isEnabled(.iapEnabled))
    }

    func testMissingKeyFallsBackToDefaultNotFalse() {
        // 只覆盖一项,其余必须回到 defaults 而不是「全 false」
        let config = ClientConfig(values: ["iap_enabled": "0"])

        XCTAssertFalse(config.isEnabled(.iapEnabled))
        XCTAssertFalse(config.isEnabled(.gameEnabled))
    }

    // MARK: - 取值格式

    func testAcceptsMultipleBooleanFormats() {
        for truthy in ["1", "true", "TRUE", "yes", "on"] {
            let config = ClientConfig(values: ["game_enabled": truthy])
            XCTAssertTrue(config.isEnabled(.gameEnabled), "`\(truthy)` 应被识别为 true")
        }

        for falsy in ["0", "false", "no", "off", ""] {
            let config = ClientConfig(values: ["game_enabled": falsy])
            XCTAssertFalse(config.isEnabled(.gameEnabled), "`\(falsy)` 应被识别为 false")
        }
    }

    func testUnknownGarbageValueIsTreatedAsOff() {
        let config = ClientConfig(values: ["game_enabled": "maybe"])
        XCTAssertFalse(config.isEnabled(.gameEnabled), "无法识别的值必须按关闭处理")
    }

    // MARK: - 等值

    func testEquality() {
        let a = ClientConfig(values: ["game_enabled": "1"])
        let b = ClientConfig(values: ["game_enabled": "1"])
        let c = ClientConfig(values: ["game_enabled": "0"])

        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }
}
