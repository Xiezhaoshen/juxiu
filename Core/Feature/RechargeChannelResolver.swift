import Foundation

/// 充值渠道。
///
/// **这不是一个普通的 UI 开关,而是一条合规不变量。**
///
/// App Store 3.1.1 规定:出售虚拟货币用于 App 内消费,必须走 IAP。
/// 违反的典型做法是「审核时藏起来、上线后放出来」——那属于 2.3.1 隐藏功能,后果比拒审更重。
///
/// 所以这里的规则是**硬编码**的,不交给服务端配置决定:
/// - iOS 上无论 `third_party_pay` 配成什么,**都不提供**支付宝/微信充值
/// - Android 上才由 `ClientConfig` 决定
///
/// 服务端能做的只有一件事:把 iOS 的内购也关掉(比如未签约时),
/// 但**永远不能**把第三方支付打开。
///
/// 接口层面同样要做拦截(见 `backend-patch/PATCHES.md` 2.2):
/// 客户端不显示按钮只是第一层,后端按 `client` 拒绝才是真正的防线 ——
/// 藏按钮属于掩盖功能,抓包就能发现。
enum RechargeChannel: String, CaseIterable {
    case iap
    case alipay
    case wechat

    var title: String {
        switch self {
        case .iap: return "App Store 内购"
        case .alipay: return "支付宝"
        case .wechat: return "微信支付"
        }
    }
}

/// 渠道解析。
struct RechargeChannelResolver {

    /// 平台。与后端 `Client` 枚举对齐:1 Android / 2 iOS / 3 小程序。
    enum Platform {
        case android
        case ios
        case miniProgram

        /// 当前运行的平台
        static var current: Platform {
            #if os(iOS)
            return .ios
            #else
            return .android
            #endif
        }
    }

    /// 计算当前可用的充值渠道。
    ///
    /// - Parameters:
    ///   - config: 服务端能力开关
    ///   - platform: 平台,默认取当前运行平台(测试时显式传入)
    static func available(config: ClientConfig,
                          platform: Platform = .current) -> [RechargeChannel] {

        switch platform {
        case .ios:
            // 唯一通道,且不受 third_party_pay 影响
            return config.isEnabled(.iapEnabled) ? [.iap] : []

        case .android, .miniProgram:
            var channels: [RechargeChannel] = []
            // Android / 小程序只能走第三方支付,没有 IAP
            if config.isEnabled(.thirdPartyPay) {
                channels.append(contentsOf: [.alipay, .wechat])
            }
            return channels
        }
    }

    /// 是否存在任何可用渠道。为 false 时充值页应展示「暂不可用」而不是空列表。
    static func hasAnyChannel(config: ClientConfig,
                              platform: Platform = .current) -> Bool {
        !available(config: config, platform: platform).isEmpty
    }
}
