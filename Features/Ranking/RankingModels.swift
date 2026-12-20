import Foundation

/// 榜单类型(`type` 参数)。
///
/// ⚠️ 取值是**推断**的:后端签名只有 `type` 这个 Integer,没有枚举注释。
/// 依据是产品里常见的三个维度(贡献 / 财富 / 魅力)以及 Android 端的榜名。
/// 真机验证时以自检页返回的数据为准 —— 如果「贡献榜」里出现的全是送礼的人,
/// 说明 1 是对的;如果出现的是自己页面的排行榜,说明取值需要调整。
enum RankScope: Int, CaseIterable {
    case contribution = 1
    case wealth = 2
    case charm = 3

    var title: String {
        switch self {
        case .contribution: return "贡献榜"
        case .wealth: return "财富榜"
        case .charm: return "魅力榜"
        }
    }
}

/// 榜单周期(`kind` 参数)。
///
/// 同样是推断:常见周期是 日 / 周 / 月 / 总。
/// 后端另有 `weekKind` 参数,含义未明 —— 先不传,让它取默认。
enum RankPeriod: Int, CaseIterable {
    case daily = 1
    case weekly = 2
    case monthly = 3
    case total = 4

    var title: String {
        switch self {
        case .daily: return "日榜"
        case .weekly: return "周榜"
        case .monthly: return "月榜"
        case .total: return "总榜"
        }
    }
}

/// 排行榜服务。
enum RankingService {

    /// 用户榜。
    ///
    /// 后端签名 `userRankListRealTime(type, kind, weekKind)`。
    /// `weekKind` 暂不传(含义未明,留默认)。
    static func fetchUsers(scope: RankScope, period: RankPeriod) async throws -> RankTable {
        let payload = try await APIClient.shared.request(
            Endpoint(
                path: API.Ranking.users, method: .get,
                parameters: Endpoint.params(
                    ("type", scope.rawValue),
                    ("kind", period.rawValue)
                )
            ),
            as: JSONArrayPayload.self
        )
        return RankTable(rawEntries: payload.items.map(RankEntry.init))
    }

    /// 房间榜。房间页的「贡献榜」用这个。
    static func fetchRoom(roomId: String,
                          scope: RankScope,
                          period: RankPeriod) async throws -> RankTable {
        let payload = try await APIClient.shared.request(
            Endpoint(
                path: API.Ranking.room, method: .get,
                parameters: Endpoint.params(
                    ("type", scope.rawValue),
                    ("kind", period.rawValue),
                    ("directId", roomId)
                )
            ),
            as: JSONArrayPayload.self
        )
        return RankTable(rawEntries: payload.items.map(RankEntry.init))
    }

    /// 公会榜。
    static func fetchGuilds(period: RankPeriod) async throws -> RankTable {
        let payload = try await APIClient.shared.request(
            Endpoint(
                path: API.Ranking.guild, method: .get,
                parameters: Endpoint.params(("kind", period.rawValue))
            ),
            as: JSONArrayPayload.self
        )
        return RankTable(rawEntries: payload.items.map(RankEntry.init))
    }
}
