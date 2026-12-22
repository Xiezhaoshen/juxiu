import Foundation

enum PhoneChangeService {

    /// 变更手机号。`user/changeMobile` POST,参数 `mobile / captcha / event`。
    /// 验证码事件与安卓一致传 `changePhone`。
    static func change(mobile: String, captcha: String) async throws {
        let trimmedMobile = mobile.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCode = captcha.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMobile.isEmpty else {
            throw APIError.business(code: -1, message: "请输入手机号")
        }
        guard !trimmedCode.isEmpty else {
            throw APIError.business(code: -1, message: "请输入验证码")
        }
        try await APIClient.shared.requestVoid(
            Endpoint(path: "user/changeMobile",
                     parameters: Endpoint.params(
                        ("mobile", trimmedMobile),
                        ("captcha", trimmedCode),
                        ("event", LoginService.SmsEvent.changePhone.rawValue)
                     ))
        )
    }

    /// 手机号校验(与安卓输入框一致):11 位、1 开头。
    static func validate(_ mobile: String) -> String? {
        let trimmed = mobile.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "请输入手机号" }
        guard trimmed.count == 11,
              trimmed.allSatisfy({ $0.isNumber }),
              trimmed.hasPrefix("1") else {
            return "请输入正确的手机号"
        }
        return nil
    }
}
