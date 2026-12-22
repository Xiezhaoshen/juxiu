import Foundation

extension API {

    /// 房间大转盘(`turnplate/*`)。
    enum RoomTurnplate {
        static let current = "turnplate/turnplate/getTurnplate"
        static let list = "turnplate/turnplate/getTurnplateList"
        static let goldCounts = "turnplate/turnplateGoodsLog/goldlist"
        static let lottery = "turnplate/turnplateGoodsLog/lottery"
        static let records = "turnplate/turnplateGoodsLog/myList"
    }
}

/// 大转盘(`TurnplateVo`)。
struct TurnplateItem: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var name: String { raw.string("name") ?? "大转盘" }
    var goldNum: String { raw.string("goldNum") ?? "0" }
    var isStart: Bool { raw.bool("isStart") ?? false }
    var goods: [JSONObject] { raw.array("turnplateGoodsList") ?? [] }
    var prizeNames: [String] {
        goods.compactMap { $0.string("name") }
    }
}

/// 我的抽奖次数(`zb_turnplate_gold`)。
struct TurnplateGoldCount: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var id: String { raw.string("id") ?? "" }
    var count: Int { raw.int("count") ?? 0 }
    var goldNum: Int { raw.int("goldNum") ?? 0 }
}

enum RoomTurnplateService {

    static func fetchList() async throws -> [TurnplateItem] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(path: API.RoomTurnplate.list, method: .get),
            as: [JSONObject].self
        ) ?? []
        return items.map(TurnplateItem.init)
    }

    /// 单个大转盘(`getTurnplate`)。列表为空时回退使用。
    static func fetchCurrent() async throws -> TurnplateItem? {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(path: API.RoomTurnplate.current, method: .get),
            as: JSONObject.self
        )
        guard let raw, !raw.isEmpty else { return nil }
        return TurnplateItem(raw)
    }

    static func fetchGoldCounts() async throws -> [TurnplateGoldCount] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(path: API.RoomTurnplate.goldCounts, method: .get),
            as: [JSONObject].self
        ) ?? []
        return items.map(TurnplateGoldCount.init)
    }

    static func lottery(roomId: String, turnplateId: String, num: Int) async throws -> [JSONObject] {
        var params: [String: String] = [
            "num": "\(num)",
            "turnplateId": turnplateId
        ]
        if !roomId.isEmpty { params["directId"] = roomId }
        let items = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.RoomTurnplate.lottery,
                method: .post,
                parameters: params
            ),
            as: [JSONObject].self
        ) ?? []
        return items
    }

    static func fetchRecords(page: Int = 1, pageSize: Int = 20) async throws -> [JSONObject] {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.RoomTurnplate.records,
                method: .get,
                parameters: Endpoint.params(
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return result.items
    }
}
