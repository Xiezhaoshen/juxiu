import Foundation

/// 公会榜(**实时**)条目。后端 `RestRankingController.unionRankList`
/// 现返回 `UnionRankVo`,列表在 `rankList`,每项是 `UnionRankListVo`:
/// `rank` / `rankIntegralNum` / 公会自身字段(`name` / `avatar` / `id` 等)。
struct GuildRankEntry: Equatable {
    let rank: Int
    let unionId: String
    let name: String
    let avatar: String?
    let score: Double

    init(_ raw: JSONObject) {
        rank = raw.int("rank", "userRank") ?? 0
        unionId = raw.string("unionId", "id") ?? ""
        name = raw.string("name", "unionName") ?? "公会"
        avatar = raw.string("avatar", "unionAvatar", "image")
        score = raw.double("rankIntegralNum", "integralNum", "allIncomeNum") ?? 0
    }

    var scoreText: String {
        String(format: "%.2f", score)
    }
}

/// 小时榜条目。`RankingHourVO`:房间/主播信息 + 积分 + 排名。
struct HourRankEntry: Equatable {
    let directId: String
    let directTitle: String
    let directImage: String?
    let userId: String
    let userName: String
    let userAvatar: String?
    let rank: Int
    let integralNum: Double
    let hourDate: String

    init(_ raw: JSONObject) {
        directId = raw.string("directId", "id") ?? ""
        directTitle = raw.string("directTitle", "title") ?? ""
        directImage = raw.string("directImage", "image")
        userId = raw.string("directUserId", "userId") ?? ""
        userName = raw.string("directUserName", "nickname") ?? "主播"
        userAvatar = raw.string("directUserAvatar", "avatar")
        rank = raw.int("rank") ?? 0
        integralNum = raw.double("integralNum", "integral_num") ?? 0
        hourDate = raw.string("hourDate", "hour_date") ?? ""
    }

    var scoreText: String {
        String(format: "%.2f", integralNum)
    }
}

/// 小时榜类型:`type` 1 直播 / 2 语聊房(后端 `RestRankingHourController`)。
enum HourRankType: Int, CaseIterable {
    case live = 1
    case voice = 2

    var title: String {
        switch self {
        case .live: return "直播"
        case .voice: return "语聊房"
        }
    }
}
