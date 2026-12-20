import Foundation

/// 深链目标。
///
/// 后端 `zb_banner` / `zb_message` 用 `skipType` + 关联字段表达「点这里去哪」。
/// 这是整套系统里**唯一一处既影响运营又影响客户端**的协议,
/// 弄错的表现是「点了轮播图没反应」或「跳到空白页」。
enum DeepLink: Equatable {
    /// 打开 H5
    case web(URL)
    /// 进直播间
    case room(roomId: String)
    /// 排行榜
    case ranking
    /// 家族/公会首页
    case family
    /// 需要刷新某个列表(不跳转)
    case refresh(section: String)
    /// 什么都不做
    case none
}

/// 深链解析。
///
/// 映射逐条对齐 Android `HomeListAdapter` 的 `switch (skipType)`:
/// ```java
/// case 2:  WebViewActivity(url = content)
/// case 3:  hzyy://rank → 排行榜;否则 WebView(url = business)
/// case 4:  什么都不做
/// case 5:  EventBus.post(REFRESH_FAMILY)
/// case RANKING_SKIP_TYPE: 排行榜
/// default: 大图预览
/// ```
///
/// `skipType == 1` 在 `SystemMessageActivity` 里有特殊语义
/// (`if (skipType != 1)` 才走通用消息详情),据此推断为「跳直播间」。
/// 这条是**推断,不是实证**,已标注并在自检页留了探针。
///
/// 做成纯函数的原因是:这段逻辑在 Android 里分别写在 `HomeListAdapter`、
/// `DressHomeAdapter`、`SystemMessageActivity` 三处,三处 case 不完全一致
/// (比如 `DressHomeAdapter` 就没有 case 5)。收敛到一个函数才能保证行为统一。
enum DeepLinkRouter {

    /// 排行榜专用的 skipType(Android `RANKING_SKIP_TYPE`)。
    /// 具体取值需以自检页实测确认,先取 6 作为兜底。
    static let rankingSkipType = 6

    /// 支持的 scheme。Android 用 `hzyy://`,iOS 同时在 Info.plist 注册了 `juxiulive`。
    private static let supportedSchemes = ["hzyy", "juxiulive"]

    /// 解析。
    /// - Parameters:
    ///   - skipType: 后端 `skipType`
    ///   - resourceId: 关联业务 ID(房间号等)
    ///   - content: H5 地址(skipType == 2 时使用)
    ///   - business: 业务字段(skipType == 3 时可能是 scheme 或 URL)
    static func resolve(skipType: Int?,
                        resourceId: String? = nil,
                        content: String? = nil,
                        business: String? = nil) -> DeepLink {

        guard let skipType else { return .none }

        if skipType == rankingSkipType {
            return .ranking
        }

        switch skipType {
        case 1:
            // 推断:跳直播间
            guard let roomId = resourceId, !roomId.isEmpty else { return .none }
            return .room(roomId: roomId)

        case 2:
            guard let url = url(from: content) else { return .none }
            return .web(url)

        case 3:
            // 支持内嵌 scheme 直接跳原生页
            if let scheme = business, let deep = resolveScheme(scheme) {
                return deep
            }
            guard let url = url(from: business) else { return .none }
            return .web(url)

        case 4:
            // 后端约定的「不跳转」占位
            return .none

        case 5:
            return .refresh(section: "family")

        default:
            // Android 的 default 是大图预览;iOS 侧对大图没有等价入口,
            // 保守返回 none,避免点一下弹个看不懂的东西
            return .none
        }
    }

    /// 解析 `hzyy://rank` 这类内部 scheme。
    static func resolveScheme(_ raw: String) -> DeepLink? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              supportedSchemes.contains(scheme) else {
            return nil
        }

        // host 或 path 都可能是目标名,两种写法都兼容:hzyy://rank 与 hzyy:rank
        let target = (url.host ?? url.path).trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()

        switch target {
        case "rank", "ranking", "home_rank":
            return .ranking
        case "family", "union", "guild":
            return .family
        case let value where value.hasPrefix("room"):
            // hzyy://room?roomId=123
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            if let roomId = components?.queryItems?.first(where: { $0.name == "roomId" })?.value {
                return .room(roomId: roomId)
            }
            // 必须显式写 `DeepLink.none` —— 函数返回 `DeepLink?`,
            // 裸写 `.none` 会被解析成 `Optional.none`(即 nil),
            // 结果就是「识别了这个 scheme 却当成没识别」,退回浏览器打开。
            return DeepLink.none
        default:
            return nil
        }
    }

    // MARK: - 工具

    private static func url(from raw: String?) -> URL? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // 后端偶尔存的是 `//host/path` 或没有 scheme 的相对地址
        if trimmed.hasPrefix("//") {
            return URL(string: "https:" + trimmed)
        }
        if let url = URL(string: trimmed), url.scheme != nil {
            return url
        }
        return URL(string: "https://" + trimmed)
    }
}
