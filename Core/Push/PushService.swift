import Foundation
import UIKit
import UserNotifications

/// APNs 推送注册。
///
/// **这是 Android 端没有的一块。**
/// Android 用极光 CID 存在 `zb_user.cid`(单字段),iOS 必须用 APNs Token,
/// 且 Token 会变(重装、恢复备份、系统升级),所以要:
/// 1. 每次启动都重新注册并上报
/// 2. 一台设备可能先后登录多个账号 → 后端需要 `zb_user_device` 表(见 backend-patch)
///
/// 后端目前**还没有**接收设备的接口,`user/device/register` 是本次新增的约定路径。
/// 在接口上线前,本类会记录 Token 并跳过上报,不阻塞启动。
final class PushService: NSObject {

    static let shared = PushService()

    private let tokenKey = "juxiu.apns.token"
    private let reportedKey = "juxiu.apns.reported"

    private override init() { super.init() }

    /// 当前 APNs Token(十六进制小写)
    var token: String? {
        UserDefaults.standard.string(forKey: tokenKey)
    }

    // MARK: - 注册

    /// 请求权限并注册远程通知。
    ///
    /// 时机很关键:**不要在 App 启动就弹权限框**,用户还没理解产品就先被问一次,
    /// 拒绝率会非常高且不可逆(iOS 只允许问一次)。
    /// 这里采用「启动时静默注册,等用户完成首次登录或进入直播间后再请求授权」的折中:
    /// `provisional` 授权可以先拿到静默推送,不弹框。
    func register() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        // 静默授权:不弹框就能收到「通知中心」的推送,后续可在合适的时机升级
        center.requestAuthorization(options: [.alert, .badge, .sound, .provisional]) { [weak self] granted, error in
            if let error {
                Log.warn("推送授权失败:\(error.localizedDescription)")
                return
            }
            Log.lifecycle("推送授权 granted=\(granted)")

            guard granted else { return }
            DispatchQueue.main.async {
                UIApplication.shared.registerForRemoteNotifications()
            }
            _ = self
        }
    }

    // MARK: - Token

    /// 系统回调拿到 Token 后调用。
    func handleDeviceToken(_ data: Data) {
        let hex = data.map { String(format: "%02x", $0) }.joined()
        let changed = (token != hex)

        UserDefaults.standard.set(hex, forKey: tokenKey)
        Log.lifecycle("APNs Token \(changed ? "已更新" : "未变化") \(Log.mask(hex))")

        // Token 变了才上报,避免每次启动都打一次接口
        if changed {
            UserDefaults.standard.removeObject(forKey: reportedKey)
        }
        reportIfNeeded()
    }

    func handleRegistrationFailure(_ error: Error) {
        Log.error("APNs 注册失败:\(error.localizedDescription)")
    }

    // MARK: - 上报

    /// 把设备与 Token 上报给后端。
    ///
    /// 端点是本次新增的约定(`user/device/register`),后端未上线时会返回 404/业务错误,
    /// 这里只记日志、不重试、不阻塞 —— 推送不该挡住用户进直播间。
    func reportIfNeeded(force: Bool = false) {
        guard let token, !token.isEmpty else { return }

        if !force, UserDefaults.standard.bool(forKey: reportedKey) {
            return
        }
        guard AuthManager.shared.isLoggedIn else {
            // 未登录时先存本地,登录成功后会再调一次
            Log.debug("未登录,暂不上报推送 Token")
            return
        }

        let endpoint = Endpoint(
            path: API.Account.registerDevice,
            parameters: Endpoint.params(
                ("platform", "ios"),
                ("pushProvider", "apns"),
                ("pushToken", token),
                ("deviceModel", Self.deviceModel),
                ("osVersion", UIDevice.current.systemVersion),
                ("appVersion", AppConfig.version),
                ("bundleId", Bundle.main.bundleIdentifier)
            )
        )

        Task {
            do {
                try await APIClient.shared.requestVoid(endpoint)
                UserDefaults.standard.set(true, forKey: self.reportedKey)
                Log.lifecycle("推送 Token 已上报")
            } catch {
                Log.warn("推送 Token 上报失败(后端接口可能未上线):\((error as? LocalizedError)?.errorDescription ?? "")")
            }
        }
    }

    /// 登出时清掉上报标记:下一个登录的账号需要重新绑定本设备。
    func resetForLogout() {
        UserDefaults.standard.removeObject(forKey: reportedKey)
    }

    // MARK: - 设备信息

    /// 机型标识,如 `iPhone15,2`。比 `UIDevice.model`("iPhone")有用得多。
    static var deviceModel: String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        let identifier = mirror.children.reduce(into: "") { result, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            result.append(Character(UnicodeScalar(UInt8(value))))
        }
        return identifier.isEmpty ? UIDevice.current.model : identifier
    }
}

// MARK: - 前台展示

extension PushService: UNUserNotificationCenterDelegate {

    /// 前台收到通知也展示出来。
    ///
    /// 默认行为是「前台不显示」,但直播场景里「有人给你送礼 / 关注你」这类通知
    /// 用户希望当场看到,而不是退出 App 后才发现。
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler:
                                    @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge])
    }

    /// 点击通知:把 payload 交给深链路由。
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let link = DeepLinkCenter.makeLink(from: info)
        Log.lifecycle("点击通知 → 深链 \(link)")
        DeepLinkCenter.shared.deliver(link)

        completionHandler()
    }
}
