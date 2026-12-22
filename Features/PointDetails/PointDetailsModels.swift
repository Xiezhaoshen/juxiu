import Foundation

extension API {
    /// 积分流水。
    ///
    /// 后端 `RestPointBillController` 只有一条 App 端接口:
    /// `GET bill/pointBill/list`,参数 `pageNum` / `pageSize` / `inOut`。
    enum PointDetails {
        static let list = "bill/pointBill/list"
    }
}

/// 积分明细的三个 Tab。
///
/// 对照 Android `PointsDetailsActivity` 与 `PointsDetailsFragment`:
/// - `PointsDetailsFragment.newInstance(0)` → 全部(不传过滤条件)
/// - `PointsDetailsFragment.newInstance(1)` → 收入
/// - `PointsDetailsFragment.newInstance(-1)` → 支出
///
/// ⚠️ Android 的 `PointsDetailsFragment` 把过滤参数名写成了 `type`,
/// 而后端 `RestPointBillController.queryPageList` 的签名是 `Integer inOut`
/// (`@ApiImplicitParam(name = "inOut", value = "收支类型(1.收入,-1.支出)")`)。
/// 这里按后端真实参数名传 `inOut`,不照抄 Android 的笔误。
enum PointBillKind: Int, CaseIterable {
    case all = 0
    case income = 1
    case expense = -1

    var title: String {
        switch self {
        case .all: return "全部"
        case .income: return "收入记录"
        case .expense: return "支出记录"
        }
    }

    /// 传给后端的 `inOut`。全部不传,避免后端把 0 当成一个不存在的过滤值。
    var inOut: Int? {
        switch self {
        case .all: return nil
        case .income: return 1
        case .expense: return -1
        }
    }
}

/// `zb_point_bill` 的一行,对应 Android `PointsDetailsBean`。
///
/// 后端字段:`id / userId / inOut / type / integralNum / message / createTime` 等。
/// 金额与说明都按多候选 key 读取,避免旧接口字段名差异导致整行空白。
struct PointBillItem {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }

    /// 收支方向:1 收入,-1 支出。缺失时按「收入」兜底。
    var isIncome: Bool {
        (raw.int("inOut", "in_out") ?? 1) >= 0
    }

    /// 绝对值金额。后端 `integralNum` 是 `BigDecimal`,JSON 里可能是数字或字符串。
    var amount: Double {
        abs(raw.double("integralNum", "integral_num", "num", "amount") ?? 0)
    }

    /// 带符号展示文本。Android 是直接拼 `+/-` 加原始字符串,这里复用已有金额格式化规则。
    var amountText: String {
        let sign = isIncome ? "+" : "-"
        return sign + WalletBill.format(amount)
    }

    /// 说明文案。空的说明不显示空白标题。
    var summary: String {
        raw.string("message", "remark", "desc", "title") ?? "积分变动"
    }

    var createTime: String {
        raw.string("createTime", "create_time", "time") ?? ""
    }

    /// 显示时间:保留到秒,与 Android 直接展示 `createTime` 一致。
    var displayTime: String {
        String(createTime.prefix(19))
    }

    /// 后端类型:1 购买装扮 / 2 转盘抽奖 / 3 杀鬼子游戏 / 4 小猫钓鱼。
    /// 只用于展示,不参与任何玩法逻辑。
    var type: Int? { raw.int("type") }
}

/// 积分明细服务。
enum PointDetailsService {

    /// 构造查询参数。
    ///
    /// 抽成独立方法便于单测确认「全部不传 inOut、收入传 1、支出传 -1」,
    /// 同时固定分页参数,避免调用方各写各的。
    static func parameters(kind: PointBillKind, page: Int, pageSize: Int = 10) -> [String: String] {
        var params: [String: String] = [
            "pageNum": String(max(page, 1)),
            "pageSize": String(max(pageSize, 1))
        ]
        if let inOut = kind.inOut {
            params["inOut"] = String(inOut)
        }
        return params
    }

    static func fetch(kind: PointBillKind,
                      page: Int,
                      pageSize: Int = 10) async throws -> (items: [PointBillItem], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.PointDetails.list,
                method: .get,
                parameters: parameters(kind: kind, page: page, pageSize: pageSize)
            ),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(PointBillItem.init), result.count)
    }

    /// 当前积分余额,用于明细页顶部展示(对应 Android `PointsDetailsActivity` 的 `tvPoints`)。
    ///
    /// `myUserCenter` 是已存在的接口;取不到时返回 nil,页面只是不显示余额,不影响列表。
    static func fetchPointBalance() async throws -> Double? {
        let raw = try await APIClient.shared.request(
            Endpoint(path: API.Account.userCenter, method: .get),
            as: JSONObject.self
        )
        let extend = raw.object("userExtend", "extend") ?? raw
        return extend.double("pointNum", "point_num", "score")
    }
}
