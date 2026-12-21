import UIKit

/// 应用入口。
///
/// 与 Android 端 `AppApplication` 对应,但职责被刻意收窄:
/// - 只做「环境装配」,不在这里初始化业务 SDK 的 UI
/// - 腾讯 TRTC / IM 的初始化都走各 Service 的 `initialize()`,
///   且都带 `canImport` 保护,Pods 未安装时编译成空实现
@main
final class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // 必须排在最前面:先注入登录态,再 bootstrap。
        // 反过来做的话 AppEnvironment 里已经读过一次 token(拿到空),
        // 后面的界面会按未登录渲染。
        ScreenshotMode.applyAuthOverride()

        AppEnvironment.bootstrap()

        // APNs 用静默授权(`.provisional`),启动时不弹权限框。
        // 用户还没理解产品就被问一次,拒绝后不可逆。
        PushService.shared.register()

        return true
    }

    // MARK: - APNs

    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushService.shared.handleDeviceToken(deviceToken)
    }

    func application(_ application: UIApplication,
                     didFailToRegisterForRemoteNotificationsWithError error: Error) {
        PushService.shared.handleRegistrationFailure(error)
    }

    // MARK: - UIScene

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }
}
