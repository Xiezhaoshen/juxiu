import Foundation

enum RankingExtrasService {

    /// 公会榜。`ranking/ranking/unionRankList`(GET,kind 1 日 / 2 周 / 3 月 / 4 总)。
    /// 现后端返回 `UnionRankVo`,列表在 `rankList`。
    static func fetchGuilds(period: RankPeriod) async throws -> [GuildRankEntry] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Ranking.guild,
                     method: .get,
                     parameters: Endpoint.params(("kind", period.rawValue))),
            as: JSONObject.self
        )
        let items = payload.array("rankList", "list")?.map(GuildRankEntry.init) ?? []
        return items.sorted { $0.rank < $1.rank }
    }

    /// 小时榜。`type` 1 直播 / 2 语聊;`current` 区分本期与上期。
    static func fetchHourly(type: HourRankType, current: Bool) async throws -> [HourRankEntry] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: current ? API.Ranking.hourly : API.Ranking.lastHourly,
                     method: .get,
                     parameters: Endpoint.params(("type", type.rawValue))),
            as: JSONArrayPayload.self
        )
        return payload.items
            .map(HourRankEntry.init)
            .sorted { $0.rank < $1.rank }
    }
}
