import XCTest
@testable import JuxiuLive

/// 充值渠道的测试。
///
/// 这组测试守的是一条**合规不变量**,不是普通业务逻辑:
/// iOS 上永远不能出现第三方支付渠道,哪怕服务端把开关配错。
final class RechargeChannelResolverTests: XCTestCase {

    // MARK: - iOS 硬规则

    func testIOSOnlyHasIAP() {
        let channels = RechargeChannelResolver.available(
            config: ClientConfig(values: ["iap_enabled": "1", "third_party_pay": "1"]),
            platform: .ios
        )

        XCTAssertEqual(channels, [.iap])
        XCTAssertFalse(channels.contains(.alipay), "iOS 绝不能出现支付宝")
        XCTAssertFalse(channels.contains(.wechat), "iOS 绝不能出现微信支付")
    }

    func testIOSIgnoresThirdPartyPayFlag() {
        // 即使服务端把 third_party_pay 配成 1,iOS 也不该放出第三方渠道
        let channels = RechargeChannelResolver.available(
            config: ClientConfig(values: ["third_party_pay": "1"]),
            platform: .ios
        )

        XCTAssertEqual(channels, [.iap], "third_party_pay 对 iOS 无效,这是客户端硬规则")
    }

    func testIOSWithoutIAPHasNoChannel() {
        let channels = RechargeChannelResolver.available(
            config: ClientConfig(values: ["iap_enabled": "0"]),
            platform: .ios
        )

        XCTAssertTrue(channels.isEmpty, "内购关闭时 iOS 无充值渠道,不能回落到第三方支付")
        XCTAssertFalse(RechargeChannelResolver.hasAnyChannel(
            config: ClientConfig(values: ["iap_enabled": "0"]),
            platform: .ios
        ))
    }

    // MARK: - Android

    func testAndroidHasThirdPartyWhenEnabled() {
        let channels = RechargeChannelResolver.available(
            config: ClientConfig(values: ["third_party_pay": "1"]),
            platform: .android
        )

        XCTAssertEqual(channels, [.alipay, .wechat])
        XCTAssertFalse(channels.contains(.iap), "Android 没有 IAP 通道")
    }

    func testAndroidWithoutThirdPartyHasNoChannel() {
        let channels = RechargeChannelResolver.available(
            config: ClientConfig(values: ["third_party_pay": "0"]),
            platform: .android
        )

        XCTAssertTrue(channels.isEmpty)
    }

    // MARK: - 默认值

    func testDefaultConfigGivesIOSOnlyIAP() {
        // 断网 / 后端未部署时落到 defaults:iOS 仍可用内购
        let channels = RechargeChannelResolver.available(config: ClientConfig(), platform: .ios)
        XCTAssertEqual(channels, [.iap])
    }

    func testChannelTitles() {
        XCTAssertEqual(RechargeChannel.iap.title, "App Store 内购")
        XCTAssertEqual(RechargeChannel.alipay.title, "支付宝")
        XCTAssertEqual(RechargeChannel.wechat.title, "微信支付")
    }

    // MARK: - 小程序

    func testMiniProgramUsesThirdParty() {
        let channels = RechargeChannelResolver.available(
            config: ClientConfig(values: ["third_party_pay": "1"]),
            platform: .miniProgram
        )
        XCTAssertEqual(channels, [.alipay, .wechat])
    }
}
