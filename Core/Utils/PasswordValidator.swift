import Foundation

/// 密码规则校验。
///
/// **服务端才是唯一的判定方**(`RestUserController.validatePassword`),
/// 客户端这道校验的目的是「别让用户白等一次网络往返」,不是安全边界。
///
/// 所以规则刻意宽松:只挡明显无效的输入(太短、含空格、两次不一致),
/// 不去强制「必须含大小写 + 数字 + 符号」——
/// 那种规则一旦与服务端不一致,用户会遇到「客户端说不行、服务端说行」的诡异体验,
/// 或者反过来「客户端放行、服务端拒绝」,而错误提示还是客户端给的,更难排查。
enum PasswordValidator {

    enum Problem: Equatable {
        case empty
        case tooShort(min: Int)
        case tooLong(max: Int)
        case containsWhitespace
        case mismatch
        /// 新密码与旧密码相同
        case sameAsOld
        /// 青少年密码要求纯数字
        case notNumeric

        var message: String {
            switch self {
            case .empty:
                return "请输入密码"
            case let .tooShort(min):
                return "密码至少 \(min) 位"
            case let .tooLong(max):
                return "密码最多 \(max) 位"
            case .containsWhitespace:
                return "密码不能包含空格"
            case .mismatch:
                return "两次输入的密码不一致"
            case .sameAsOld:
                return "新密码不能与旧密码相同"
            case .notNumeric:
                return "青少年密码只能是数字"
            }
        }
    }

    /// 普通密码长度区间
    static let defaultMin = 6
    static let defaultMax = 20

    /// 校验新密码。
    /// - Parameters:
    ///   - new: 新密码(去首尾空白后比较,但内部空格视为非法)
    ///   - confirm: 确认密码
    ///   - old: 旧密码(可选,传了就检查是否重复)
    static func validate(new: String,
                         confirm: String,
                         old: String? = nil,
                         min: Int = defaultMin,
                         max: Int = defaultMax) -> Problem? {

        let trimmed = new.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.isEmpty { return .empty }
        if trimmed.count < min { return .tooShort(min: min) }
        if trimmed.count > max { return .tooLong(max: max) }

        // 内部空格不合法 —— 手机端输入空格几乎都是误触。
        // 注意要检查 trim 之后的字符串:用户从别处复制密码时,
        // 首尾常带空格,那种情况应当放行。
        if trimmed.contains(where: { $0 == " " || $0 == "\t" || $0 == "\n" }) {
            return .containsWhitespace
        }

        guard new == confirm else { return .mismatch }

        if let old, !old.isEmpty, old == new {
            return .sameAsOld
        }

        return nil
    }

    /// 青少年模式密码校验。
    ///
    /// 与登录密码不同,青少年模式是**家长随手设的四位数字**,
    /// Android 端也按 4~6 位处理。用 `defaultMin`(6)会把它误判成太短。
    static func validateTeenagerPassword(_ password: String) -> Problem? {
        let trimmed = password.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.isEmpty { return .empty }
        if trimmed.count < 4 { return .tooShort(min: 4) }
        if trimmed.count > 6 { return .tooLong(max: 6) }
        if !trimmed.allSatisfy(\.isNumber) { return .notNumeric }

        return nil
    }

    /// 青少年密码是否全部由数字组成。UI 用它决定键盘类型。
    static func isNumericTeenagerPassword(_ password: String) -> Bool {
        !password.isEmpty && password.allSatisfy(\.isNumber)
    }

    /// 手机号简单校验(11 位数字)。服务端会再校验一次归属地。
    static func isPlausibleMobile(_ mobile: String) -> Bool {
        let trimmed = mobile.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count == 11 && trimmed.allSatisfy(\.isNumber)
    }
}
