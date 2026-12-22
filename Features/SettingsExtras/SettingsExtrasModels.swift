import Foundation

extension API {

    /// 设置扩展页用到的接口。
    ///
    /// 逐条对照现有后端:
    /// - `user/changePwd` = `RestUserController.changePwd`
    /// - `sms/checkSend` = `RestSmsController.checkSend`(GET)
    /// - `app/version/queryLastVersion` = `RestVersionController.queryLastVersion`
    enum SettingsExtras {
        static let changePwd = "user/changePwd"
        static let checkSmsCode = "sms/checkSend"
        static let lastVersion = "app/version/queryLastVersion"
    }
}

/// 手机验证码修改密码表单校验。
///
/// 后端 `changePwd(type=2)` 只校验登录态与两次新密码,验证码由安卓在
/// `MobileVerificationActivity` 里先用 `sms/checkSend` 校验。这里保留同样的顺序,
/// 所以表单同时校验手机号、验证码和密码。
enum PhonePasswordChangeForm {

    enum Problem: Equatable {
        case mobileInvalid
        case codeEmpty
        case password(PasswordValidator.Problem)

        var message: String {
            switch self {
            case .mobileInvalid:
                return "请输入正确的手机号"
            case .codeEmpty:
                return "请输入验证码"
            case let .password(problem):
                return problem.message
            }
        }
    }

    static func validate(mobile: String,
                         code: String,
                         newPassword: String,
                         confirmPassword: String) -> Problem? {
        let trimmedMobile = mobile.trimmingCharacters(in: .whitespacesAndNewlines)
        guard PasswordValidator.isPlausibleMobile(trimmedMobile) else {
            return .mobileInvalid
        }

        let trimmedCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCode.isEmpty else {
            return .codeEmpty
        }

        if let problem = PasswordValidator.validate(new: newPassword, confirm: confirmPassword) {
            return .password(problem)
        }
        return nil
    }
}

/// App 版本信息(`VersionVO`)。
///
/// 后端 `RestVersionController.queryLastVersion` 返回的字段不是 Android
/// `VersionInfoBean` 的那套 `versionCode` / `downloadUrl`,而是
/// `name / version / content / musted / url`。这里以后端真实字段为准。
struct AppVersionInfo {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var name: String { raw.string("name") ?? "新版本" }
    /// 版本号(整数,不是 versionName)
    var version: Int { raw.int("version") ?? 0 }
    var content: String { raw.string("content") ?? "" }
    /// 1 表示强制更新
    var isForced: Bool { (raw.int("musted") ?? 0) == 1 }
    var urlString: String { raw.string("url") ?? "" }

    var updateURL: URL? {
        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return nil
        }
        return url
    }

    /// 与本地 `CFBundleVersion` 比较。不是纯数字时不做判断,避免误弹更新。
    func isNewer(thanBuild build: String) -> Bool {
        let trimmed = build.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let local = Int(trimmed) else { return false }
        return version > local
    }
}
