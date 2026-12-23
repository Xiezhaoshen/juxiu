import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(_ scene: UIScene,
               willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        let tabBar = RootTabBarController()
        window.rootViewController = tabBar
        window.makeKeyAndVisible()
        self.window = window

        // CI 截图模式:按启动参数切到指定 Tab(详见 ScreenshotMode)
        ScreenshotMode.apply(to: tabBar)
        ScreenshotMode.applyPage(to: tabBar)

        AuthManager.shared.onSessionExpired = { [weak self] in
            self?.presentLogin()
        }

        // 根控制器就绪后再安装深链处理器,并消费启动时暂存的深链
        DeepLinkCenter.shared.install { [weak self] link in
            self?.open(link)
        }

        // 冷启动时通过 URL / 通知进来的情况
        if let urlContext = connectionOptions.urlContexts.first,
           let link = DeepLinkRouter.resolveScheme(urlContext.url.absoluteString) {
            DeepLinkCenter.shared.deliver(link)
        }
    }

    // MARK: - URL

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        for context in URLContexts {
            guard let link = DeepLinkRouter.resolveScheme(context.url.absoluteString) else {
                Log.warn("无法识别的 URL:\(context.url.absoluteString)")
                continue
            }
            DeepLinkCenter.shared.deliver(link)
        }
    }

    // MARK: - 跳转

    private func open(_ link: DeepLink) {
        switch link {
        case let .room(roomId):
            pushRoom(roomId: roomId)

        case let .web(url):
            UIApplication.shared.open(url, options: [:]) { success in
                if !success { Log.warn("无法打开链接 \(url)") }
            }

        case .ranking:
            // 排行榜页在 P2 后半段实现,先给出明确反馈而不是静默失败
            toast("排行榜页面开发中")

        case .family:
            toast("家族页面开发中")

        case let .refresh(section):
            // 通知某个列表刷新。目前只有家族用到(对应 Android EventBus.REFRESH_FAMILY)
            NotificationCenter.default.post(name: .deepLinkRefresh,
                                            object: nil,
                                            userInfo: ["section": section])

        case .none:
            break
        }
    }

    private func pushRoom(roomId: String) {
        guard !roomId.isEmpty else { return }
        guard let tab = window?.rootViewController as? UITabBarController,
              let nav = tab.selectedViewController as? UINavigationController else {
            Log.warn("根控制器未就绪,跳过进房")
            return
        }

        // 已经在直播间就不重复压栈
        if nav.topViewController is RoomViewController { return }

        let room = RoomViewController(roomId: roomId, anchorUserId: nil)
        room.hidesBottomBarWhenPushed = true
        nav.pushViewController(room, animated: true)
    }

    private func presentLogin() {
        guard let window, window.rootViewController?.presentedViewController == nil else { return }
        let login = UINavigationController(rootViewController: LoginViewController())
        login.modalPresentationStyle = .fullScreen
        window.rootViewController?.present(login, animated: true)
    }

    private func toast(_ message: String) {
        guard let window, let host = window.rootViewController else { return }
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        host.present(alert, animated: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            alert.dismiss(animated: true)
        }
    }
}

// MARK: - 通知名

extension Notification.Name {
    /// 深链要求刷新某个列表
    static let deepLinkRefresh = Notification.Name("juxiu.deepLink.refresh")
}
