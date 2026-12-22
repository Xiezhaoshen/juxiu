import Foundation

extension API {
    enum WalletExtras {
        /// 钻石流水。安卓 `URL_USERACCOUNT_INCOMEBILL`:
        /// `bill/integralBill/diamondList`(GET)。
        ///
        /// 后端 `RestIntegralBillController.diamondList(userId, inOut, monthDay)`:
        /// - `inOut` 可选,1 收入 / -1 支出
        /// - `monthDay` 可选,格式 `yyyy-MM`
        /// - `pageNum` / `pageSize` 由 MyBatis-Plus 分页拦截器消费
        static let diamondBill = "bill/integralBill/diamondList"
    }
}

/// 钻石明细筛选项。
///
/// 后端 `inOut` 的语义是 1 进 / -1 出(见 `DiamondBill` 实体注释),
/// 客户端用枚举收敛,避免各页面散落写 magic number。
enum DiamondBillFilter: Int, CaseIterable {

    case all = 0
    case income = 1
    case expense = 2

    var title: String {
        switch self {
        case .all: return "全部"
        case .income: return "收入"
        case .expense: return "支出"
        }
    }

    /// 传给后端的 `inOut`;全部时不传,让后端返回该月所有流水。
    var inOut: Int? {
        switch self {
        case .all: return nil
        case .income: return 1
        case .expense: return -1
        }
    }
}

/// 后端 `bill/integralBill/diamondList` 的一行(`DiamondBill`)。
///
/// 字段来自实体:`message` 说明、`integralNum` 钻石数、`inOut` 收支方向、
/// `type` 业务类型、`createTime` 创建时间。
/// 不声明 `Equatable`:内部持有 `JSONObject`,它包含 `[String: Any]`。
struct DiamondBillRecord {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }

    /// 展示标题:优先后端给的 `message`,其次按 `type` 翻译,最后兜底。
    var title: String {
        raw.string("message", "remark", "title") ?? typeName
    }

    var time: String {
        raw.string("createTime", "create_time", "updateTime") ?? ""
    }

    /// 金额取绝对值。展示符号由 `isIncome` 决定,不信任金额正负号。
    var amount: Double {
        abs(raw.double("integralNum", "integral_num", "num") ?? 0)
    }

    /// 方向:1 进 / -1 出。缺失时按金额正负推断。
    var isIncome: Bool {
        if let direction = raw.int("inOut", "in_out") {
            return direction >= 0
        }
        return (raw.double("integralNum", "integral_num", "num") ?? 0) >= 0
    }

    var type: Int? { raw.int("type") }

    /// 业务类型文案。映射来自后端 `DiamondBill` 实体注释
    /// (1 兑换金币 / 2 礼物收益 / 4 心动连线 / 5 转化星钻 / 6 房主分成 /
    /// 8 歌单收益 / 10 钻石分销收益 / 99 提现)。
    /// 3、7 是公会分成,后端查询已排除,这里只做兜底映射。
    var typeName: String {
        switch type {
        case 1: return "兑换金币"
        case 2: return "礼物收益"
        case 3: return "公会分成到账"
        case 4: return "心动连线"
        case 5: return "转化星钻"
        case 6: return "房主分成"
        case 7: return "公会即时分成"
        case 8: return "歌单收益"
        case 10: return "钻石分销收益"
        case 99: return "提现"
        default: return "钻石明细"
        }
    }

    /// 带符号金额:`+1,200` / `-50`。
    var amountText: String {
        (isIncome ? "+" : "-") + WalletBill.format(amount)
    }
}

/// 账单月份导航(纯逻辑,便于单测)。
///
/// 安卓 `UserWalletDiamondFragment` 的时间选择器可选 2000-01 至今;
/// 这里用不依赖时区的 `yyyy-MM` 字符串运算,避免月初跨时区出错。
enum BillMonthNavigator {

    /// 安卓选择器的最早月份。
    static let earliestMonth = "2000-01"

    /// 当前月份,`yyyy-MM`。
    static func currentMonth(now: Date = Date(), timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = calendar.dateComponents([.year, .month], from: now)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        return String(format: "%04d-%02d", year, month)
    }

    /// 月份平移。`shifted("2026-01", by: -1)` → `"2025-12"`。
    static func shifted(_ month: String, by delta: Int) -> String {
        guard let (year, value) = parse(month) else { return month }
        let total = year * 12 + (value - 1) + delta
        let newYear = total >= 0 ? total / 12 : (total - 11) / 12
        let newMonth = total - newYear * 12 + 1
        return String(format: "%04d-%02d", newYear, newMonth)
    }

    /// 展示标题:`2026-12` → `2026年12月`。
    static func displayTitle(_ month: String) -> String {
        guard let (year, value) = parse(month) else { return month }
        return "\(year)年\(value)月"
    }

    /// 能否继续往后翻。当前月及以后不允许,和安卓上限一致。
    static func canGoForward(from month: String,
                             now: Date = Date(),
                             timeZone: TimeZone = .current) -> Bool {
        month < currentMonth(now: now, timeZone: timeZone)
    }

    /// 能否继续往前翻,最早到 `2000-01`。
    static func canGoBackward(from month: String) -> Bool {
        month > earliestMonth
    }

    private static func parse(_ month: String) -> (Int, Int)? {
        let parts = month.split(separator: "-")
        guard parts.count == 2,
              let year = Int(parts[0]),
              let value = Int(parts[1]),
              year > 0,
              (1...12).contains(value) else {
            return nil
        }
        return (year, value)
    }
}
