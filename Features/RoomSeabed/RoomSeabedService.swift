import Foundation

/// 海底探险网络层。
///
/// 只做 HTTP 与 JSON → 模型转换，阶段/余额/开奖校验全部交给页面和
/// `RoomSeabedLogic.swift` 里的纯逻辑，便于单测。
enum RoomSeabedService {

    // MARK: - 游戏

    /// `GET game/gameSeabed/getGameConfig`：露珠余额 + 海洋生物列表。
    static func fetchGameConfig() async throws -> SeabedGameConfig {
        let raw = try await APIClient.shared.request(
            Endpoint(path: API.Seabed.gameConfig, method: .get),
            as: JSONObject.self
        )
        return SeabedGameConfig(raw)
    }

    /// `GET game/gameSeabed/gameStatus`：开关、可下注标记、整轮倒计时。
    static func fetchGameStatus() async throws -> SeabedStatus {
        let raw = try await APIClient.shared.request(
            Endpoint(path: API.Seabed.gameStatus, method: .get),
            as: JSONObject.self
        )
        return SeabedStatus(raw)
    }

    /// `POST game/gameSeabed/batchBet`，JSON body：
    /// `{"betList":[{"seabedId":"...","dewNum":1}],"directId":"..."}`。
    /// 后端是「追加下注」语义，响应里的 `betRecordList[].dewNum` 是累计值。
    static func batchBet(roomId: String, items: [SeabedBetItem]) async throws -> SeabedBatchBetResult {
        guard !items.isEmpty else {
            throw APIError.business(code: -1, message: "请选择海洋生物")
        }

        let betList: [[String: Any]] = items.map { item in
            ["seabedId": item.seabedId, "dewNum": item.dewNum]
        }
        let endpoint = Endpoint(
            path: API.Seabed.batchBet,
            jsonBody: [
                "betList": betList,
                "directId": roomId
            ]
        )
        let raw = try await APIClient.shared.request(endpoint, as: JSONObject.self)
        return SeabedBatchBetResult(raw)
    }

    // MARK: - 记录 / 公告

    /// `GET game/gameSeabed/consumeRecord`：后台返回 `TableDataInfo`，当前实现
    /// 不分页（Controller 里 `startPage()` 被注释），直接取全部 `rows`。
    static func fetchConsumeRecords() async throws -> [SeabedConsumeRecord] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Seabed.consumeRecord, method: .get),
            as: PageResult<JSONObject>.self
        )
        return payload.items.map(SeabedConsumeRecord.init)
    }

    /// `GET game/gameSeabed/exploreRecord`：最近开奖记录，后端会 `startPage()`，
    /// 所以显式传分页参数。默认 100 条（Controller 注释写的是最近 100 场）。
    static func fetchExploreRecords() async throws -> [SeabedExploreRecord] {
        let payload = try await APIClient.shared.request(
            Endpoint(
                path: API.Seabed.exploreRecord,
                method: .get,
                parameters: Endpoint.params(
                    ("pageNum", 1),
                    ("pageSize", 100)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return payload.items.map(SeabedExploreRecord.init)
    }

    /// `GET game/gameSeabed/winAnnouncement`：最近 50 条中奖公告。
    /// 公告只是装饰信息，失败时返回空数组，不阻塞主玩法。
    static func fetchWinAnnouncements() async -> [SeabedWinAnnouncement] {
        do {
            let payload = try await APIClient.shared.request(
                Endpoint(path: API.Seabed.winAnnouncement, method: .get),
                as: JSONArrayPayload.self
            )
            return payload.items.map(SeabedWinAnnouncement.init)
        } catch {
            Log.warn("海底探险中奖公告加载失败：\((error as? LocalizedError)?.errorDescription ?? "")")
            return []
        }
    }

    // MARK: - 规则 / 汇率配置

    /// `GET config/queryConfig?configGroup=protocol&configName=seabedMessage`。
    /// Android `AgreementUtils.getConfigByGroup(..., "seabedMessage", "protocol")`
    /// 用的是同一个配置项。返回值可能是 H5 链接，也可能是纯文本。
    static func fetchRuleValue() async throws -> String? {
        let raw = try await APIClient.shared.request(
            Endpoint(
                path: API.Config.query,
                method: .get,
                parameters: Endpoint.params(
                    ("configGroup", "protocol"),
                    ("configName", "seabedMessage")
                )
            ),
            as: JSONObject.self
        )
        return raw.string("configValue")
    }

    /// 后端 `GameSeabedServiceImpl` 结算时从
    /// `config(gameSeabed, dewdropToDiamond)` 读取汇率；IM 信令也带同一字段。
    /// 这里作为信令汇率缺失时的兜底读取，不编造。
    static func fetchDewdropRate() async -> Int? {
        do {
            let raw = try await APIClient.shared.request(
                Endpoint(
                    path: API.Config.query,
                    method: .get,
                    parameters: Endpoint.params(
                        ("configGroup", "gameSeabed"),
                        ("configName", "dewdropToDiamond")
                    )
                ),
                as: JSONObject.self
            )
            guard let text = raw.string("configValue") else { return nil }
            if let value = Int(text) {
                return max(0, value)
            }
            if let value = Double(text) {
                return max(0, Int(value.rounded()))
            }
            return nil
        } catch {
            Log.warn("海底探险汇率配置读取失败：\((error as? LocalizedError)?.errorDescription ?? "")")
            return nil
        }
    }

    // MARK: - 露珠兑换

    /// `POST game/gameSeabed/getGoods`：当前绑定的探险礼物（`giftType = 6`）。
    static func fetchGoods() async throws -> SeabedGoods {
        let raw = try await APIClient.shared.request(
            Endpoint(path: API.Seabed.goods),
            as: JSONObject.self
        )
        return SeabedGoods(raw)
    }

    /// `POST game/gameSeabed/receiveDew`（表单）：
    /// `goodsId / goodsNum / toUserId / directId`。`toUserId` 必须是房主。
    static func receiveDew(goodsId: String,
                           goodsNum: Int,
                           toUserId: String,
                           directId: String) async throws -> SeabedReceiveDewResponse {
        let raw = try await APIClient.shared.request(
            Endpoint(
                path: API.Seabed.receiveDew,
                parameters: Endpoint.params(
                    ("goodsId", goodsId),
                    ("goodsNum", goodsNum),
                    ("toUserId", toUserId),
                    ("directId", directId)
                )
            ),
            as: JSONObject.self
        )
        return SeabedReceiveDewResponse(raw)
    }

    // MARK: - 房间

    /// 入口可能只拿到 roomId，这里从房间详情补房主用户 id（`toUserId`）。
    /// 参数与 `RoomViewController.loadRoom` 一致：`directSeedingId` + `joinRoom`。
    static func resolveAnchorUserId(roomId: String) async throws -> String? {
        let raw = try await APIClient.shared.request(
            Endpoint(
                path: API.Live.roomDetail,
                parameters: Endpoint.params(
                    ("directSeedingId", roomId),
                    ("joinRoom", 0)
                )
            ),
            as: JSONObject.self
        )
        let value = RoomDetail(raw).anchorUserId
        return value.isEmpty ? nil : value
    }
}
