import Foundation

/// 公会流水类型。安卓 `FamilyIncomeRecordsFragment` 的注释:
/// 1 房间收礼 / 2 私信收礼 / 3 动态收礼 / 4 红包收礼 / 5 活动收礼。
enum GuildIncomeType: Int, CaseIterable {
    case roomGift = 1
    case privateGift = 2
    case dynamicGift = 3
    case redPacket = 4
    case activity = 5

    var title: String {
        switch self {
        case .roomGift: return "房间收礼"
        case .privateGift: return "私信收礼"
        case .dynamicGift: return "动态收礼"
        case .redPacket: return "红包收礼"
        case .activity: return "活动收礼"
        }
    }

    var shortTitle: String {
        switch self {
        case .roomGift: return "房间"
        case .privateGift: return "私信"
        case .dynamicGift: return "动态"
        case .redPacket: return "红包"
        case .activity: return "活动"
        }
    }
}

/// 流水时间范围。安卓默认 3 = 本月。
enum GuildIncomeDateType: Int, CaseIterable {
    case today = 1
    case week = 2
    case month = 3

    var title: String {
        switch self {
        case .today: return "今日"
        case .week: return "本周"
        case .month: return "本月"
        }
    }
}

struct GuildIncomeDetail: Equatable {
    let dayDate: String
    let incomeNum: Double
    let message: String

    init(_ raw: JSONObject) {
        dayDate = raw.string("dayDate", "day_date") ?? ""
        incomeNum = raw.double("incomeNum", "income_num") ?? 0
        message = raw.string("message", "msg", "desc") ?? ""
    }
}

struct GuildIncomeDay: Equatable {
    let dayDate: String
    let incomeNum: Double
    let details: [GuildIncomeDetail]

    init(_ raw: JSONObject) {
        dayDate = raw.string("dayDate", "day_date") ?? ""
        incomeNum = raw.double("incomeNum", "income_num") ?? 0
        details = (raw.array("detailList", "detail_list") ?? []).map(GuildIncomeDetail.init)
    }
}

/// 给表格用的一维行:每个日期一行,其下每条明细一行。
enum GuildIncomeRow: Equatable {
    case day(GuildIncomeDay)
    case detail(GuildIncomeDetail)

    static func flatten(_ days: [GuildIncomeDay]) -> [GuildIncomeRow] {
        var rows: [GuildIncomeRow] = []
        for day in days {
            rows.append(.day(day))
            rows.append(contentsOf: day.details.map(GuildIncomeRow.detail))
        }
        return rows
    }
}
