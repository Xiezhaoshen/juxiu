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
}
