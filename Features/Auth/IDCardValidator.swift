import Foundation

/// 身份证 / 手机号校验。
///
/// 对齐安卓 `RealAuthActivity` 的前置校验(那边用第三方 `IDCard.IDCardValidate`)。
/// **客户端校验只为少发一次无效请求**:后端 `faceRecognition` 还会再校验一次
/// (身份证长度 + 年龄 ≥ 18),两边结论不一致时以后端为准。
///
/// 之所以把规则写全(含 ISO 7064 校验位),是因为这里一旦放行,
/// 用户要点提交、等网络、再被服务端打回,体验比本地直接报错差得多。
enum IDCardValidator {

    enum Invalid: String, Error, LocalizedError, Equatable {
        case empty = "请输入身份证号码"
        case wrongLength = "身份证号码应为 18 位"
        case illegalCharacters = "身份证号码格式错误"
        case badBirthday = "身份证号码里的出生日期不合法"
        case badChecksum = "身份证号码校验位不正确"
        case underage = "需年满 18 岁才可认证"

        var errorDescription: String? { rawValue }
    }

    /// ISO 7064:1983 MOD 11-2 的加权因子
    private static let weights = [7, 9, 10, 5, 8, 4, 2, 1, 6, 3, 7, 9, 10, 5, 8, 4, 2]
    /// 余数 0...10 对应的校验码
    private static let checksumChars: [Character] = Array("10X98765432")

    /// 通过返回 nil,不通过返回原因。
    static func validate(_ raw: String,
                         now: Date = Date(),
                         calendar: Calendar = Calendar(identifier: .gregorian)) -> Invalid? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        guard !value.isEmpty else { return .empty }
        guard value.count == 18 else { return .wrongLength }

        let chars = Array(value)
        guard chars.prefix(17).allSatisfy({ $0.isASCII && $0.isNumber }) else {
            return .illegalCharacters
        }
        let last = chars[17]
        guard (last.isASCII && last.isNumber) || last == "X" else {
            return .illegalCharacters
        }

        guard let birthday = parseBirthday(chars) else { return .badBirthday }

        let age = calendar.dateComponents([.year], from: birthday, to: now).year ?? 0
        guard age >= 18 else { return .underage }

        var sum = 0
        for (index, char) in chars.prefix(17).enumerated() {
            guard let digit = char.wholeNumberValue else { return .illegalCharacters }
            sum += digit * weights[index]
        }
        guard checksumChars[sum % 11] == last else { return .badChecksum }

        return nil
    }

    /// 从第 7–14 位解析出生日期。
    private static func parseBirthday(_ chars: [Character]) -> Date? {
        let text = String(Array(chars[6..<14]))
        guard text.count == 8,
              let year = Int(text.prefix(4)),
              let month = Int(text.dropFirst(4).prefix(2)),
              let day = Int(text.dropFirst(6).prefix(2)),
              (1900...2100).contains(year),
              (1...12).contains(month),
              (1...31).contains(day) else {
            return nil
        }

        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        let calendar = Calendar(identifier: .gregorian)
        guard let date = calendar.date(from: components) else { return nil }

        // 回读一次:「2 月 30 日」会被 date(from:) 自动进位成 3 月 2 日,得排除
        let back = calendar.dateComponents([.year, .month, .day], from: date)
        guard back.year == year, back.month == month, back.day == day else { return nil }
        return date
    }

    /// 手机号。安卓用 `RegexUtils.isMobileExact`,同一条规则:1 开头、第二位 3–9、共 11 位。
    static func phoneError(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return "请输入手机号码" }
        if value.range(of: "^1[3-9][0-9]{9}$", options: .regularExpression) == nil {
            return "请输入正确的手机号码"
        }
        return nil
    }
}
