import Foundation
import UIKit

/// 登录服务。
///
/// 参数签名逐条对齐后端 `RestUserController`:
/// - 密码登录:`user/login`          → `mobile` / `password` / `client` / `cid` / `isCancel`
/// - 验证码登录:`user/loginForCaptcha` → `mobile` / `captcha` / `event` / `client` / `cid`
/// - 三方登录:`user/mobileThirdLogin` → `openId` / `client` / `cid`
/// - 发验证码:`sms/aliSend`
///
/// `client` 必须传 **2**(iOS)。后端 `Client` 枚举:1 Android / 2 iOS / 3 小程序,
/// 它决定 token 在 Redis 里的 key 与设备互踢策略,传错会导致后续推送、设备识别异常。
enum LoginService {

    /// 短信验证码用途。后端 `CommonConstant.SMS_EVENT_*`。
    enum SmsEvent: String {
        case login
        case register
        case forget
        case changePwd
        case changePayPwd
        case changePhone
        case verifyPhone
        case bindThird
    }

    // MARK: - 密码登录

    static func login(mobile: String, password: String) async throws -> LoginResult {
        let endpoint = Endpoint(
            path: API.Account.login,
            parameters: Endpoint.params(
                ("mobile", mobile),
                ("password", password),
                ("client", AppConfig.clientId),
                ("cid", DeviceInfo.pushId),
                ("isCancel", 0)
            ),
            requiresAuth: false
        )
        return try await APIClient.shared.request(endpoint, as: LoginResult.self)
    }

    /// 靓号登录:`user/loginByShowId` → `showId` / `password` / `client` / `cid`。
    ///
    /// 安卓 `LoginIdActivity` 的同一套参数;`showId` 是用户资料里的靓号。
    static func loginByShowId(showId: String, password: String) async throws -> LoginResult {
        let endpoint = Endpoint(
            path: API.Account.loginByShowID,
            parameters: showIdLoginParameters(showId: showId, password: password),
            requiresAuth: false
        )
        return try await APIClient.shared.request(endpoint, as: LoginResult.self)
    }

    /// 靓号登录参数(纯函数,便于单测)。
    static func showIdLoginParameters(showId: String, password: String) -> [String: String] {
        Endpoint.params(
            ("showId", showId),
            ("password", password),
            ("client", AppConfig.clientId),
            ("cid", DeviceInfo.pushId)
        )
    }

    // MARK: - 注册

    /// 注册(`user/register`)。参数与 Android `RegisterActivity` 一致:
    /// `mobile / captcha / password / event=register / client / cid / inviteCode`。
    static func register(mobile: String,
                         captcha: String,
                         password: String,
                         inviteCode: String = "") async throws -> LoginResult {
        let endpoint = Endpoint(
            path: API.Account.register,
            parameters: Endpoint.params(
                ("mobile", mobile),
                ("captcha", captcha),
                ("password", password),
                ("event", SmsEvent.register.rawValue),
                ("client", AppConfig.clientId),
                ("cid", DeviceInfo.pushId),
                ("inviteCode", inviteCode)
            ),
            requiresAuth: false
        )
        return try await APIClient.shared.request(endpoint, as: LoginResult.self)
    }

    // MARK: - 验证码登录

    static func sendSmsCode(mobile: String, event: SmsEvent = .login) async throws {
        let endpoint = Endpoint(
            path: API.Account.sendSmsCode,
            parameters: Endpoint.params(
                ("mobile", mobile),
                ("event", event.rawValue)
            ),
            requiresAuth: false
        )
        try await APIClient.shared.requestVoid(endpoint)
        Log.authLog("验证码已发送 \(Log.mask(mobile))")
    }

    static func login(mobile: String, captcha: String, event: SmsEvent = .login) async throws -> LoginResult {
        let endpoint = Endpoint(
            path: API.Account.loginByCaptcha,
            parameters: Endpoint.params(
                ("mobile", mobile),
                ("captcha", captcha),
                ("event", event.rawValue),
                ("client", AppConfig.clientId),
                ("cid", DeviceInfo.pushId),
                ("isCancel", 0)
            ),
            requiresAuth: false
        )
        return try await APIClient.shared.request(endpoint, as: LoginResult.self)
    }

    // MARK: - 三方登录

    /// 第三方 / Apple 登录统一入口。
    ///
    /// - Parameter openId: 三方唯一标识。Apple 用 `credential.user`,
    ///   微信/QQ 用各自 SDK 返回的 openid
    static func thirdPartyLogin(openId: String) async throws -> LoginResult {
        let endpoint = Endpoint(
            path: API.Account.thirdPartyLogin,
            parameters: Endpoint.params(
                ("openId", openId),
                ("client", AppConfig.clientId),
                ("cid", DeviceInfo.pushId)
            ),
            requiresAuth: false
        )
        return try await APIClient.shared.request(endpoint, as: LoginResult.self)
    }

    /// Sign in with Apple。
    ///
    /// 注意:后端目前没有专门的 Apple 登录端点,`UserThird.platform`
    /// 里 `3` 被注释为 ios。P3 需要后端补一个校验 `identityToken` 的接口,
    /// 在那之前这里复用三方登录通道,`openId` 传 Apple 的稳定用户标识。
    @MainActor
    static func appleLogin() async throws -> LoginResult {
        let credential = try await AppleSignInManager.shared.signIn()

        // identityToken / nonce 必须一并送后端验签,见 P3 清单
        Log.authLog("Apple 凭据已获取 nonce=\(Log.mask(credential.nonce))")

        return try await withApplePayload(credential)
    }

    private static func withApplePayload(_ credential: AppleSignInManager.Credential) async throws -> LoginResult {
        // 后端补齐 Apple 校验接口后,把这两个字段一起发过去
        _ = credential.identityToken
        _ = credential.nonce
        return try await thirdPartyLogin(openId: credential.userIdentifier)
    }

    // MARK: - 登录后

    /// 登录成功后统一处理:写 token、拉 userSig、连 IM、绑推送。
    @MainActor
    static func completeSignIn(_ result: LoginResult) async {
        AuthManager.shared.signIn(with: result)

        // 有些登录通道不返回 userSig,单独补拉一次
        if TokenStore.shared.imUserSig == nil {
            await Self.refreshUserSig()
        }

        // 登录后才有 token,才能把设备绑定到账号
        PushService.shared.reportIfNeeded(force: true)
    }

    /// 主动拉取 IM userSig。后端 `/user/obtainUsersig` 返回 `{ userSig: "..." }`。
    static func refreshUserSig() async {
        do {
            let raw = try await APIClient.shared.request(
                Endpoint(path: API.Account.obtainUserSig),
                as: JSONObject.self
            )
            if let sig = raw.string("userSig") {
                TokenStore.shared.imUserSig = sig
                Log.authLog("已获取 userSig")
            }
        } catch {
            Log.error("获取 userSig 失败:\((error as? LocalizedError)?.errorDescription ?? "")")
        }
    }
}

// MARK: - 设备信息

enum DeviceInfo {

    /// 推送标识。
    ///
    /// Android 用极光 CID(`zb_user.cid`);iOS 应改用 APNs Token。
    /// P3 后端补 `zb_user_device` 表后可替换。
    static var pushId: String {
        // 没有接入 APNs 前先用一个稳定的设备占位,避免传空导致后端判空
        if let stored = UserDefaults.standard.string(forKey: "juxiu.device.pushId") {
            return stored
        }
        let generated = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        UserDefaults.standard.set(generated, forKey: "juxiu.device.pushId")
        return generated
    }
}
