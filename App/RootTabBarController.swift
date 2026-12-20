import UIKit

/// 主容器:首页 / 广场 / 消息 / 我的。
///
/// 与 Android `MainActivity` 的 4 Tab 对齐(`HighlightTabView`)。
/// P0 只挂载「首页」与「我的(调试入口)」,其余占位。
final class RootTabBarController: UITabBarController {

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.Color.background
        configureAppearance()
        configureChildren()
    }

    private func configureAppearance() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = Theme.Color.surface
        appearance.shadowColor = Theme.Color.separator

        let item = appearance.stackedLayoutAppearance
        item.normal.iconColor = Theme.Color.textTertiary
        item.normal.titleTextAttributes = [
            .foregroundColor: Theme.Color.textTertiary,
            .font: Theme.Font.caption
        ]
        item.selected.iconColor = Theme.Color.brand
        item.selected.titleTextAttributes = [
            .foregroundColor: Theme.Color.brand,
            .font: Theme.Font.caption
        ]

        tabBar.standardAppearance = appearance
        if #available(iOS 15.0, *) {
            tabBar.scrollEdgeAppearance = appearance
        }
    }

    private func configureChildren() {
        // 4 个 Tab 与 Android `MainActivity` 对齐:首页 / 广场 / 消息 / 我的。
        // 「接口自检」不在 Tab 里 —— 它是调试用的,从 设置 → 接口自检 进入,
        // 不让普通用户在日常路径上看到。
        let home = HomeViewController()
        home.tabBarItem = UITabBarItem(title: "首页",
                                       image: UIImage(systemName: "house"),
                                       selectedImage: UIImage(systemName: "house.fill"))

        let square = SquareViewController()
        square.tabBarItem = UITabBarItem(title: "广场",
                                         image: UIImage(systemName: "square.grid.2x2"),
                                         selectedImage: UIImage(systemName: "square.grid.2x2.fill"))

        let message = MessageViewController()
        message.tabBarItem = UITabBarItem(title: "消息",
                                          image: UIImage(systemName: "bubble.left"),
                                          selectedImage: UIImage(systemName: "bubble.left.fill"))

        let profile = ProfileViewController()
        profile.tabBarItem = UITabBarItem(title: "我的",
                                          image: UIImage(systemName: "person"),
                                          selectedImage: UIImage(systemName: "person.fill"))

        viewControllers = [
            UINavigationController(rootViewController: home),
            UINavigationController(rootViewController: square),
            UINavigationController(rootViewController: message),
            UINavigationController(rootViewController: profile)
        ]
    }
}
