import Foundation

/// 提现方式。枚举值跟后端 `UserWithdraw.withdrawType` 一致:
/// 1 支付宝 / 2 微信 / 3 银行卡(安卓 `WithdrawActivity` 的 type)。
enum WithdrawMethod: Int, CaseIterable, Equatable {
    case alipay = 1
    case wechat = 2
    case bank = 3

    var title: String {
        switch self {
        case .alipay: return "支付宝"
        case .wechat: return "微信"
        case .bank: return "银行卡"
        }
    }
}

/// 后端 `user/userAccount/myAccount` 的账户与绑定状态。
struct WithdrawAccount: Equatable {
    let diamondNum: Double
    let integralNum: Double
    let zfbIsBind: Bool
    let wxIsBind: Bool
    let cardIsBind: Bool
    let zfbName: String?
    let aliAccountNo: String?
    let wxName: String?

    init(_ raw: JSONObject) {
        diamondNum = raw.double("diamondNum", "diamond_num") ?? 0
        integralNum = raw.double("integralNum", "integral_num") ?? 0
        zfbIsBind = (raw.int("zfbIsBind", "zfb_is_bind") ?? 0) == 1
        wxIsBind = (raw.int("wxIsBind", "wx_is_bind") ?? 0) == 1
        cardIsBind = (raw.int("cardIsBind", "card_is_bind") ?? 0) == 1
        zfbName = raw.string("zfbName", "zfb_name")
        aliAccountNo = raw.string("aliAccountNo", "ali_account_no")
        wxName = raw.string("wxName", "wx_name")
    }

    func isBound(_ method: WithdrawMethod) -> Bool {
        switch method {
        case .alipay: return zfbIsBind
        case .wechat: return wxIsBind
        case .bank: return cardIsBind
        }
    }

    /// 当前方式用于展示的绑定账号。
    func boundAccount(_ method: WithdrawMethod) -> String? {
        switch method {
        case .alipay: return aliAccountNo ?? zfbName
        case .wechat: return wxName
        case .bank: return nil
        }
    }
}

/// 用户银行卡。对应 `user/userAccountBank/bankList` 的元素。
struct BankCard: Equatable {
    let id: String
    let userId: String
    let cardRealName: String
    let cardBankName: String
    let cardBankNo: String
    let cardBankOpening: String
    let createTime: String

    init(_ raw: JSONObject) {
        id = raw.string("id") ?? ""
        userId = raw.string("userId") ?? ""
        cardRealName = raw.string("cardRealName") ?? ""
        cardBankName = raw.string("cardBankName") ?? ""
        cardBankNo = raw.string("cardBankNo") ?? ""
        cardBankOpening = raw.string("cardBankOpening") ?? ""
        createTime = raw.string("createTime") ?? ""
    }

    init(id: String,
         userId: String = "",
         cardRealName: String,
         cardBankName: String,
         cardBankNo: String,
         cardBankOpening: String,
         createTime: String = "") {
        self.id = id
        self.userId = userId
        self.cardRealName = cardRealName
        self.cardBankName = cardBankName
        self.cardBankNo = cardBankNo
        self.cardBankOpening = cardBankOpening
        self.createTime = createTime
    }

    var maskedNumber: String {
        let digits = cardBankNo.filter(\.isNumber)
        let tail = String(digits.suffix(4))
        return tail.isEmpty ? cardBankNo : "**** **** **** \(tail)"
    }

    var displayTitle: String {
        [cardBankName, maskedNumber].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

/// 提现记录。对应 `user/userWithdraw/withdrawList` 的 rows。
struct WithdrawRecord: Equatable {
    let id: String
    let money: Double
    let realMoney: Double
    let serviceChargeNum: Double
    let integralNum: Double
    let status: Int
    let withdrawType: Int
    let failureReason: String
    let auditOpinion: String
    let createTime: String
    let bankId: String

    init(_ raw: JSONObject) {
        id = raw.string("id") ?? ""
        money = raw.double("money") ?? 0
        realMoney = raw.double("realMoney", "real_money") ?? 0
        serviceChargeNum = raw.double("serviceChargeNum", "service_charge_num") ?? 0
        integralNum = raw.double("integralNum", "integral_num") ?? 0
        status = raw.int("status") ?? 0
        withdrawType = raw.int("withdrawType", "withdraw_type") ?? 0
        failureReason = raw.string("failureReason", "failure_reason") ?? ""
        auditOpinion = raw.string("auditOpinion", "audit_opinion") ?? ""
        createTime = raw.string("createTime", "create_time") ?? ""
        bankId = raw.string("bankId", "bank_id") ?? ""
    }

    var statusText: String {
        switch status {
        case 0: return "审核中"
        case 1: return "审核未通过"
        case 2: return "审核已通过"
        default: return "处理中"
        }
    }

    var methodTitle: String {
        WithdrawMethod(rawValue: withdrawType)?.title ?? "提现"
    }
}

/// 提现配置。三个值在后端是分接口查询的:
/// `config/queryConfig?configGroup=userWithdraw&configName=withdrawRatio` 等。
struct WithdrawConfig: Equatable {
    let withdrawRatio: Double?
    /// 最低提现金额(元)
    let minMoney: Double?
    /// 1 元人民币等于多少星钻(后端 `moneyConvert/moneyToDiamond`)
    let diamondsPerYuan: Double?
    /// 提现说明链接(后端 `userWithdraw/withdrawalRule`)
    let ruleURL: String?

    init(withdrawRatio: Double? = nil,
         minMoney: Double? = nil,
         diamondsPerYuan: Double? = nil,
         ruleURL: String? = nil) {
        self.withdrawRatio = withdrawRatio
        self.minMoney = minMoney
        self.diamondsPerYuan = diamondsPerYuan
        self.ruleURL = ruleURL
    }

    var minDiamonds: Double? {
        guard let minMoney, let diamondsPerYuan, diamondsPerYuan > 0 else { return nil }
        return minMoney * diamondsPerYuan
    }
}

enum WithdrawFormError: LocalizedError, Equatable {
    case amountRequired
    case invalidAmount
    case exceedsBalance(Double)
    case belowMinimum(Double)
    case methodRequired
    case accountNotBound(WithdrawMethod)
    case bankCardRequired
    case bankCardInvalid

    var errorDescription: String? {
        switch self {
        case .amountRequired:
            return "请输入提现金额"
        case .invalidAmount:
            return "请输入正确的提现金额"
        case .exceedsBalance(let available):
            return "可提现星钻不足，当前可提现 \(WithdrawFormatter.diamonds(available))"
        case .belowMinimum(let minMoney):
            return "最低提现 \(WithdrawFormatter.money(minMoney)) 元"
        case .methodRequired:
            return "请选择提现方式"
        case .accountNotBound(let method):
            switch method {
            case .alipay: return "请先绑定支付宝"
            case .wechat: return "请先绑定微信收款"
            case .bank: return "请先绑定并选择银行卡"
            }
        case .bankCardRequired:
            return "请选择提现银行卡"
        case .bankCardInvalid:
            return "请输入正确的银行卡号"
        }
    }
}

/// 表单校验纯逻辑。页面只负责取字段,方便单测覆盖边界。
enum WithdrawFormValidator {

    static func validateAmount(_ raw: String,
                               availableDiamonds: Double,
                               config: WithdrawConfig) -> WithdrawFormError? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .amountRequired }
        guard let amount = Double(text), amount.isFinite, amount > 0 else {
            return .invalidAmount
        }
        if amount > availableDiamonds + 0.0001 {
            return .exceedsBalance(availableDiamonds)
        }
        if let minMoney = config.minMoney,
           let rate = config.diamondsPerYuan,
           rate > 0,
           amount / rate + 0.0001 < minMoney {
            return .belowMinimum(minMoney)
        }
        return nil
    }

    static func validateMethod(_ method: WithdrawMethod?,
                               account: WithdrawAccount?,
                               selectedBankId: String?) -> WithdrawFormError? {
        guard let method else { return .methodRequired }
        if let account, !account.isBound(method) {
            return .accountNotBound(method)
        }
        if method == .bank, (selectedBankId ?? "").isEmpty {
            return .bankCardRequired
        }
        return nil
    }
}

/// 银行卡号校验,与安卓 `BindingBankPayActivity.isValidCardNumber` 一致:
/// 16~19 位数字 + Luhn 校验。
enum BankCardValidator {

    static func validate(_ raw: String) -> String? {
        let number = raw.filter { !$0.isWhitespace && $0 != "-" }
        guard (16...19).contains(number.count),
              number.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            return "请输入正确的银行卡号"
        }
        return luhnValid(number) ? nil : "请输入正确的银行卡号"
    }

    static func luhnValid(_ digits: String) -> Bool {
        var sum = 0
        var alternate = false
        for character in digits.reversed() {
            guard let digit = character.wholeNumberValue else { return false }
            var value = digit
            if alternate {
                value *= 2
                if value > 9 { value -= 9 }
            }
            sum += value
            alternate.toggle()
        }
        return !digits.isEmpty && sum % 10 == 0
    }
}

/// 金额展示。
enum WithdrawFormatter {

    static func money(_ value: Double) -> String {
        String(format: "%.2f", value)
    }

    static func diamonds(_ value: Double) -> String {
        if value == value.rounded() {
            return String(format: "%.0f", value)
        }
        return String(format: "%.2f", value)
    }
}
