import Foundation

/// 钱包流水。
///
/// 对应后端多张流水表,字段命名并不统一:
/// - `zb_integral_bill`(金币/消费)
/// - `zb_diamond_two_bill`(星钻)
/// - `zb_user_recharge`(充值)
///
/// 共有的语义是:**有方向的金额**(进账 / 出账)+ 类型 + 关联资源。
/// Android 那边用 `in_out` 的 `1 / -1` 表示方向,`type` 用 1~99 的枚举。
/// 这里把方向与金额拆成两个字段,避免只拿到负数金额时误判。
struct WalletBill {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "billId") ?? "" }
    /// 展示标题:优先业务备注,其次类型名
    var title: String {
        raw.string("message", "remark", "title", "typeName", "name") ?? "流水"
    }
    /// 时间
    var time: String {
        raw.string("createTime", "create_time", "payTime", "time") ?? ""
    }

    /// 原始金额(可能带符号,也可能全是正数靠 `inOut` 区分)
    private var rawAmount: Double {
        raw.double("integralNum", "num", "amount", "money", "price") ?? 0
    }

    /// 方向:0 出账 / 1 进账。缺失时按金额正负推断。
    private var inOut: Int? {
        if let value = raw.int("inOut", "in_out", "direction") { return value }
        return nil
    }

    /// 是否为进账
    var isIncome: Bool {
        if let inOut {
            // 后端是 1 进 / -1 出(Android `in_out`)
            return inOut >= 0
        }
        return rawAmount >= 0
    }

    /// 绝对值金额。展示时符号由 `isIncome` 决定,不依赖后端给正负号。
    var amount: Double { abs(rawAmount) }

    /// 带符号的展示文本:`+1,200` / `-50`
    var amountText: String {
        let sign = isIncome ? "+" : "-"
        return sign + Self.format(amount)
    }

    /// 业务类型(1 充值 / 2 送礼 / … 具体枚举在后端注释里,客户端不硬编码语义)
    var type: Int? { raw.int("type") }

    /// 关联资源 ID(订单号、礼物 ID、房间 ID 等)
    var resourceId: String? { raw.string("resourceId", "orderNo", "outTradeNo") }

    /// 状态文案(充值单才有)
    var statusText: String? {
        guard let status = raw.int("orderStatus", "status") else { return nil }
        switch status {
        case 1: return "待支付"
        case 2: return "已完成"
        case 3: return "已关闭"
        default: return nil
        }
    }

    // MARK: - 格式化

    /// 金额格式化。
    ///
    /// 三个规则:
    /// 1. 整数不带小数点(流水里 99% 是整数,带 `.0` 很吵)
    /// 2. 超过 1 万用「万」,但**不超过 2 位小数**
    /// 3. 千分位加分节符,金额一眼能读数
    static func format(_ value: Double) -> String {
        let absolute = abs(value)

        if absolute >= 10000 {
            let wan = absolute / 10000
            if wan == wan.rounded() {
                return "\(Int(wan))万"
            }
            // 超过 100 万不再带小数 —— 「123.5万」读起来不如「123万」利落
            if wan >= 100 {
                return "\(Int(wan.rounded()))万"
            }
            return String(format: "%.1f万", wan)
        }

        if absolute == absolute.rounded() {
            return Self.grouped(Int(absolute))
        }
        return String(format: "%.2f", absolute)
    }

    /// 千分位分节。`1200` → `1,200`
    private static func grouped(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}

/// 流水类别(决定调哪个接口)
///
/// 后端只有两类流水接口,没有独立的「充值明细」:
/// - `bill/integralBill/integralList(inOut, monthDay)` 金币
/// - `bill/integralBill/diamondTwoList(inOut, monthDay)` 星钻
///
/// 原来还有个「充值」Tab 指向 `userAccount/rechargeBill`,那个接口**不存在**,
/// 所以去掉了 —— 留着只会让用户看到一个永远加载失败的页面。
enum BillKind: Int, CaseIterable {
    case integral
    case diamond

    var title: String {
        switch self {
        case .integral: return "金币"
        case .diamond: return "星钻"
        }
    }

    /// 对应接口路径
    var path: String {
        switch self {
        case .integral: return API.Wallet.integralBill
        case .diamond: return API.Wallet.diamondTwoBill
        }
    }
}

/// 按日期分组。
///
/// 流水列表如果不分组,连着十几条同一天的数据会显得很乱;
/// 分组后用户可以快速定位「昨天」「上周」。
struct BillSection {

    let date: String
    let bills: [WalletBill]

    /// 按 `createTime` 的日期部分分组,保持后端返回的原始顺序
    /// (后端已经按时间倒序,再排一次反而可能打乱)。
    static func group(_ bills: [WalletBill]) -> [BillSection] {
        var order: [String] = []
        var buckets: [String: [WalletBill]] = [:]

        for bill in bills {
            let date = Self.dateKey(from: bill.time)
            if buckets[date] == nil {
                order.append(date)
                buckets[date] = []
            }
            buckets[date]?.append(bill)
        }

        return order.map { BillSection(date: $0, bills: buckets[$0] ?? []) }
    }

    /// 从 `"2026-12-20 11:30:00"` 取 `"2026-12-20"`;格式不认识就归到「更早」
    static func dateKey(from time: String) -> String {
        let trimmed = time.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 10 else { return "更早" }
        let prefix = String(trimmed.prefix(10))
        // 简单校验是不是 yyyy-MM-dd
        let pattern = #"^\d{4}-\d{2}-\d{2}$"#
        if prefix.range(of: pattern, options: .regularExpression) != nil {
            return prefix
        }
        return "更早"
    }
}
