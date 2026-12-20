import Foundation

/// 登录态管理。
///
/// 职责边界刻意收窄为「凭据 + 当前用户」,不做页面跳转;
/// 跳转由 `SceneDelegate` 通过 `onSessionExpired` 回调处理,
/// 避免出现 Android 端那种 `ICallback` 里直接 `EventBus.post(LOGIN_SIGN)`
/// 然后到处 `ActivityUtils.getTopActivity()` 的隐式耦合。
final class AuthManager {

    static let shared = AuthManager()

    private(set) var currentUser: UserProfile?

    /// token 过期时的回调(主线程)。
    var onSessionExpired: (() -> Void)?

    var isLoggedIn: Bool {
        guard let token = TokenStore.shared.token else { return false }
        return !token.isEmpty
    }

    private init() {
        APIClient.shared.onSessionExpired = { [weak self] in
            self?.handleSessionExpired()
        }
    }

    // MARK: - 生命周期

    /// App 启动时恢复上次会话。
    ///
    /// 这里**不**立刻发起网络校验——那会让冷启动多一次串行请求。
    /// 真正的校验交给第一个需要登录的接口:token 失效时后端返回 `code = 2`,
    /// 由 `APIClient` 抛 `tokenExpired`,再回调到这里。
    func restoreSession() {
        if isLoggedIn {
            Log.authLog("恢复本地会话 userId=\(Log.mask(TokenStore.shared.userId))")
        } else {
            Log.authLog("无本地会话,等待登录")
        }
    }

    // MARK: - 登录 / 登出

    func signIn(with result: LoginResult) {
        TokenStore.shared.token = result.resolvedToken
        if let profile = result.userVo {
            TokenStore.shared.userId = profile.id ?? profile.userId
            TokenStore.shared.imUserSig = profile.userSig
            currentUser = profile
            Log.authLog("登录成功 nickname=\(profile.displayName)")
        }
        IMService.shared.loginWithCachedCredentials()
    }

    func signOut() {
        TokenStore.shared.clear()
        currentUser = nil
        IMService.shared.logout()
        // 下一个登录的账号需要重新绑定本设备
        PushService.shared.resetForLogout()
        Log.authLog("已登出")
    }

    // MARK: - 过期处理

    func handleSessionExpired() {
        guard isLoggedIn else { return }
        Log.authLog("会话过期,清理本地凭据")
        signOut()
        DispatchQueue.main.async { [weak self] in
            self?.onSessionExpired?()
        }
    }
}
