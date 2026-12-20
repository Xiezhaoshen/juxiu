import Foundation

/// 房间内在线的观众。
///
/// 对应接口 `direct/directSeeding/viewsList`(Android `URL_ROOM_ONLINE_LIST`)。
/// 服务端用 Redis Set 维护在线列表,靠客户端 60s 心跳续期 ——
/// 所以这个列表**天然会有几秒延迟**,不该作为「谁在线」的强一致依据。
struct RoomViewer {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var userId: String { raw.string("userId", "user_id", "id") ?? "" }
    var nickname: String { raw.string("nickname", "nickName", "userName") ?? "观众" }
    var avatar: String? { raw.string("userAvatar", "userImage", "avatar", "headImg") }
    /// 财富等级
    var wealthLevel: Int? { raw.int("wealthId", "wealthLevel", "grade") }
    /// 爵位等级
    var peerageLevel: Int? { raw.int("peerageId", "peerageLevel") }
    /// 是否在麦上
    var isOnSeat: Bool { raw.bool("isWheat", "onSeat") ?? false }
    /// 是否房主或管理
    var identity: Int? { raw.int("userIdentity", "identity") }

    var role: RoomRole { RoomRole(userIdentity: identity) }

    /// 排序用:房主 > 管理 > 麦上用户 > 普通观众
    /// 服务端返回的顺序不保证,这里自己排一遍,避免列表每次刷新位置乱跳。
    var sortWeight: Int {
        switch role {
        case .host: return 0
        case .admin: return 1
        case .audience: return isOnSeat ? 2 : 3
        }
    }
}

/// 榜单条目。
///
/// 对应接口 `ranking/ranking/directRankList`(Android `URL_ROOM_RANKING_LIST`)。
/// 房间内有多个榜:贡献榜(送礼)、财富榜、魅力榜。
/// 后端用 `type` 区分,这里保留原始值便于排查。
struct RankEntry {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    /// 名次。服务端通常不返回,按数组下标补齐(见 `RankTable.normalize`)
    /// 名次。实测榜单条目用 `userRank`(不是 `rank`)。
    var rank: Int? { raw.int("userRank", "rank", "ranking", "sort", "no") }
    /// 用户主键。榜单条目里字段名是 `id`(整条记录就是用户对象)。
    var userId: String { raw.string("userId", "user_id", "id") ?? "" }
    var nickname: String { raw.string("nickname", "nickName", "userName") ?? "用户" }
    /// 头像。实测榜单返回的字段名是 `userAvatar`(不是 `userImage`)。
    var avatar: String? { raw.string("userAvatar", "userImage", "avatar", "headImg") }
    /// 分值(金币数或魅力值)
    /// 榜单数值。实测条目字段是 `rankIntegralNum`(不是 `integralNum`,
    /// 后者只出现在 `data` 顶层,表示"当前用户"的数值)。
    var score: Double {
        raw.double("rankIntegralNum", "integralNum", "num", "score", "count", "gold") ?? 0
    }

    var scoreText: String {
        if score >= 10000 {
            return String(format: "%.1f万", score / 10000)
        }
        return String(format: "%.0f", score)
    }
}

/// 榜单表格。
///
/// 干一件服务端不做的事:**补齐名次**。
/// 后端返回的数组常常没有 `rank` 字段,前端如果直接显示下标,
/// 遇到并列或分页时就会错位。
struct RankTable {

    enum Kind: String, CaseIterable {
        case wealth = "财富榜"
        case charm = "魅力榜"
        case weeklyStar = "周星榜"

        /// 后端 `type` 参数,实测为 `1 财富榜 / 2 魅力榜 / 3 周星榜`。
        /// 房间里的「贡献榜」看的是送礼最多的人,对应财富榜(type=1)。
        var serverType: Int {
            switch self {
            case .wealth: return 1
            case .charm: return 2
            case .weeklyStar: return 3
            }
        }
    }

    let entries: [RankEntry]

    init(rawEntries: [RankEntry]) {
        // 服务端给的 rank 优先;缺失的按「上一个名次 + 1」补,
        // 这样同分并列的情况也能对上(服务端若给了相同 rank 就保持相同)
        var lastRank = 0
        entries = rawEntries.map { entry in
            guard let rank = entry.rank, rank > 0 else {
                lastRank += 1
                return RankEntry(JSONObject(Self.injectRank(lastRank, into: entry.raw.raw)))
            }
            lastRank = rank
            return entry
        }
    }

    private static func injectRank(_ rank: Int, into dict: [String: Any]) -> [String: Any] {
        var result = dict
        result["rank"] = rank
        return result
    }

    var isEmpty: Bool { entries.isEmpty }

    /// 前三名(用于领奖台展示)
    var podium: [RankEntry] { Array(entries.prefix(3)) }

    /// 第 4 名开始(用于列表)
    var rest: [RankEntry] { Array(entries.dropFirst(3)) }
}
