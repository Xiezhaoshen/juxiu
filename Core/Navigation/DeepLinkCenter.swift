import Foundation

/// 深链中转。
///
/// 存在的理由:深链可能在**界面还没准备好的时候**到达
/// (冷启动点推送、App 未挂载根控制器时收到通知),
/// 直接跳转会丢事件。
///
/// 所以这里做「先暂存,后消费」:
/// 谁解析出深链就 `deliver`,谁有能力跳转就注册 `handler` 并 `flush`。
final class DeepLinkCenter {

    static let shared = DeepLinkCenter()

    /// 尚未被消费的深链
    private(set) var pending: DeepLink?

    /// 跳转处理器。由 `SceneDelegate` 在根控制器就绪后安装。
    private var handler: ((DeepLink) -> Void)?

    private init() {}

    /// 投递一个深链。有处理器就立即执行,否则暂存。
    func deliver(_ link: DeepLink) {
        guard link != .none else { return }

        if let handler {
            Log.lifecycle("深链直达 \(link)")
            handler(link)
        } else {
            Log.lifecycle("深链暂存(界面未就绪) \(link)")
            pending = link
        }
    }

    /// 安装处理器并消费暂存的深链。
    func install(handler: @escaping (DeepLink) -> Void) {
        self.handler = handler

        if let pending {
            Log.lifecycle("消费暂存深链 \(pending)")
            self.pending = nil
            handler(pending)
        }
    }

    func uninstall() {
        handler = nil
    }

    /// 清掉暂存(例如用户手动退出登录后不该再跳)
    func clear() {
        pending = nil
    }

    // MARK: - 从后端字段构造

    /// 从推送 payload / 消息记录构造深链。
    ///
    /// 字段名与后端 `zb_message` 一致:`skipType` / `skipResourceId`。
    /// APNs 或 IM 透传时字段可能在 `ext` / `custom` 里,这里一并兼容。
    static func makeLink(from payload: [AnyHashable: Any]) -> DeepLink {
        let skipType = intValue(payload["skipType"] ?? payload["skip_type"])
        let resourceId = (payload["skipResourceId"] ?? payload["skip_resource_id"]) as? String
        let content = payload["content"] as? String
        let business = payload["business"] as? String

        return DeepLinkRouter.resolve(skipType: skipType,
                                      resourceId: resourceId,
                                      content: content,
                                      business: business)
    }

    private static func intValue(_ any: Any?) -> Int? {
        if let value = any as? Int { return value }
        if let value = any as? NSNumber { return value.intValue }
        if let value = any as? String { return Int(value) }
        return nil
    }
}
