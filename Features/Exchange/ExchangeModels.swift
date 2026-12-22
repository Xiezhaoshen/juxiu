import Foundation

/// 兑换档位。对应 `recharge/queryRechargeMenu?type=2` 的每一行:
/// `money` = 能换到的星币数,`price` = 需要消耗的星钻数。
/// 安卓 `ExchangeRoseActivity` 走的就是 `type=2`(星钻兑换金币)。
struct ExchangeOption: Equatable {
    let id: String
    let money: Double
    let price: Double

    init(_ raw: JSONObject) {
        id = raw.string("id") ?? ""
        money = raw.double("money", "num") ?? 0
        price = raw.double("price") ?? 0
    }

    init(id: String, money: Double, price: Double) {
        self.id = id
        self.money = money
        self.price = price
    }

    /// 卡片主文案:能换到的数量。
    var receiveText: String {
        "\(ExchangeFormatter.number(money)) 星币"
    }

    /// 卡片副文案:需要消耗的星钻数。
    var costText: String {
        "\(ExchangeFormatter.number(price)) 星钻"
    }
}

enum ExchangeError: LocalizedError, Equatable {
    case amountRequired
    case invalidAmount
    case belowMinimum(Int)
    case exceedsBalance(Double)
    case rateUnavailable

    var errorDescription: String? {
        switch self {
        case .amountRequired: return "请输入兑换数量"
        case .invalidAmount: return "请输入正确的兑换数量"
        case .belowMinimum(let minimum): return "起兑数量：\(minimum) 星钻"
        case .exceedsBalance(let available):
            return "星钻余额不足，当前可用 \(ExchangeFormatter.number(available)) 星钻"
        case .rateUnavailable: return "兑换比例暂不可用，请稍后再试"
        }
    }
}

/// 兑换表单校验。安卓的规则是整数且 ≥ 100;这里允许输入框为空时用选中的档位。
enum ExchangeFormValidator {

    static let minimum = 100

    static func validate(_ raw: String, available: Double) -> ExchangeError? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .amountRequired }
        guard let value = Double(text), value.isFinite, value > 0 else {
            return .invalidAmount
        }
        guard value.rounded() == value else { return .invalidAmount }
        if value < Double(minimum) {
            return .belowMinimum(minimum)
        }
        if value > available + 0.0001 {
            return .exceedsBalance(available)
        }
        return nil
    }

    /// 用档位校验时,只校验余额即可(档位本身已由后端配置)。
    static func validate(option: ExchangeOption, available: Double) -> ExchangeError? {
        if option.price <= 0 { return .invalidAmount }
        if option.price > available + 0.0001 {
            return .exceedsBalance(available)
        }
        return nil
    }
}

enum ExchangeFormatter {

    static func number(_ value: Double) -> String {
        if value == value.rounded() {
            return String(format: "%.0f", value)
        }
        return String(format: "%.2f", value)
    }
}
