import Foundation

/// 设置扩展服务。
enum SettingsExtrasService {

    // MARK: 手机验证码修改密码

    /// 校验修改密码验证码。
    ///
    /// 安卓 `MobileVerificationActivity`(mType=1)用 `changePwd` 事件发码并调
    /// `sms/checkSend`;校验通过后才进入新密码表单。
    static func verifyPasswordChangeSms(mobile: String, captcha: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.SettingsExtras.checkSmsCode,
                method: .get,
                parameters: Endpoint.params(
                    ("mobile", mobile),
                    ("event", LoginService.SmsEvent.changePwd.rawValue),
                    ("captcha", captcha)
                )
            )
        )
    }

    /// 手机验证码修改登录密码。
    ///
    /// 后端 `changePwd(type=2)` 的参数签名是 `type / oldPwd / newPwd /
    /// confirmNewPwd`;`type=2` 时 `oldPwd` 不需要传。与安卓
    /// `ModifyPasswordActivity` 提交的字段一致。
    static func changePasswordBySms(newPassword: String, confirmPassword: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.SettingsExtras.changePwd,
                parameters: Endpoint.params(
                    ("type", 2),
                    ("newPwd", newPassword),
                    ("confirmNewPwd", confirmPassword)
                )
            )
        )
        Log.net("已通过手机验证码修改登录密码")
    }

    // MARK: 检查更新

    /// 查询 iOS 最新版本。后端参数 `type`:1 Android / 2 iOS。
    static func fetchLastVersion() async throws -> AppVersionInfo {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.SettingsExtras.lastVersion,
                parameters: Endpoint.params(("type", AppConfig.clientId)),
                requiresAuth: false
            ),
            as: JSONObject.self
        )
        guard let raw, !raw.isEmpty else {
            throw APIError.business(code: -1, message: "暂无版本信息")
        }
        return AppVersionInfo(raw)
    }
}
