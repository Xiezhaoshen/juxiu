import UIKit

/// 截图模式。
///
/// **为什么需要它**:CI 里没法用手点击 App，但「界面到底长什么样」是
/// 静态检查和编译都回答不了的问题 —— 布局错位、约束冲突、空白页，
/// 只有真的跑起来截图才看得见。
///
/// 做法:用启动参数指定要看第几个 Tab，CI 逐个启动 + 截图。
/// 相比「定时自动轮播」，每次启动固定一个页面更可靠 ——
/// 不会因为启动慢半拍就拍错页。
///
/// 用法(只在 Debug 构建里生效):
/// ```
/// xcrun simctl launch booted com.juxiu.live -DshScreenshotMode -DshScreenshotTab 2
/// ```
enum ScreenshotMode {

    /// 是否处于截图模式。必须同时是 Debug 构建，避免混进发布包。
    static var isEnabled: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-DshScreenshotMode")
        #else
        return false
        #endif
    }

    /// 要展示的 Tab 序号(nil 表示不干预)。
    static var tabIndex: Int? {
        guard isEnabled else { return nil }
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-DshScreenshotTab"),
              index + 1 < args.count,
              let value = Int(args[index + 1]) else {
            return nil
        }
        return value
    }

    /// 按启动参数切换 Tab。越界时不动，避免把 App 卡死。
    static func apply(to tabBar: UITabBarController) {
        guard let index = tabIndex,
              index >= 0,
              index < (tabBar.viewControllers?.count ?? 0) else {
            return
        }
        tabBar.selectedIndex = index
        Log.debug("截图模式:切换到 Tab \(index)")
    }

    /// 截图用的二级页面。
    enum Page: String, CaseIterable {
        case wallet
        case profileEdit
        case settings
        case invite
        case certification
        case guild
        case ranking
        case interactions
        case anchorCenter
        case myRooms
        case giftActivity
        case broadcast
        case loginId
        case rankingRules
    }

    static var page: Page? {
        guard isEnabled else { return nil }
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-DshScreenshotPage"),
              index + 1 < args.count else { return nil }
        return Page(rawValue: args[index + 1])
    }

    /// 按 `-DshScreenshotPage` 直接 push 到二级页面。
    /// 每个二级页面都会经过正常的导航/加载流程,比静态检查更能发现布局问题。
    static func applyPage(to tabBar: UITabBarController) {
        guard let page else { return }

        let tabIndex: Int
        let controller: UIViewController
        switch page {
        case .wallet:
            tabIndex = 3
            controller = WalletViewController()
        case .profileEdit:
            tabIndex = 3
            controller = ProfileEditViewController()
        case .settings:
            tabIndex = 3
            controller = SettingsViewController()
        case .invite:
            tabIndex = 3
            controller = InviteCenterViewController()
        case .certification:
            tabIndex = 3
            controller = CertificationViewController()
        case .guild:
            tabIndex = 3
            controller = GuildListViewController()
        case .ranking:
            tabIndex = 3
            controller = RankingViewController()
        case .interactions:
            tabIndex = 2
            controller = MessageSegmentsViewController(kind: .likes)
        case .anchorCenter:
            tabIndex = 3
            controller = AnchorCenterViewController()
        case .myRooms:
            tabIndex = 3
            controller = MyRoomsViewController()
        case .giftActivity:
            tabIndex = 3
            controller = GiftActivityViewController()
        case .broadcast:
            tabIndex = 0
            controller = BroadcastSetupViewController()
        case .loginId:
            tabIndex = 3
            controller = LoginIdViewController()
        case .rankingRules:
            tabIndex = 3
            controller = RankingRulesViewController()
        }

        guard let nav = tabBar.viewControllers?[tabIndex] as? UINavigationController else {
            return
        }
        tabBar.selectedIndex = tabIndex
        controller.hidesBottomBarWhenPushed = true
        nav.pushViewController(controller, animated: false)
        Log.debug("截图模式:打开二级页面 \(page.rawValue)")
    }

    /// 从启动参数注入登录态。
    ///
    /// 模拟器构建没有签名 entitlement，Keychain 读写全是 -34018，
    /// 不注入的话所有页面都按「未登录」渲染，截出来只能看到空态。
    ///
    /// 参数形如：
    /// ```
    /// -DshAuthToken <jwt> -DshAuthUserId <id>
    /// ```
    /// 只在 Debug 构建 + 截图模式下生效。
    static func applyAuthOverride() {
        guard isEnabled else { return }

        let args = ProcessInfo.processInfo.arguments
        func value(after flag: String) -> String? {
            guard let index = args.firstIndex(of: flag), index + 1 < args.count else {
                return nil
            }
            let raw = args[index + 1]
            return raw.isEmpty ? nil : raw
        }

        let token = value(after: "-DshAuthToken")
        let userId = value(after: "-DshAuthUserId")
        guard token != nil || userId != nil else { return }

        TokenStore.applyDebugOverride(token: token, userId: userId)
    }
}
