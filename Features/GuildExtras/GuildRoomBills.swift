import Foundation

extension API {
    enum GuildExtra {
        /// 公会房间流水(GET,`directId / type / pageNum / pageSize`)。
        static let roomBills = "union/union/unionRoomBillList"
        /// 发放金币(GET,`unionId / toUserId / num`)。
        static let giveCoin = "union/union/giveCoin"
    }
}

/// 公会房间流水项(`FamilyRoomDetailsBean.BudgetListDTO`)。
struct GuildRoomBill: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var id: String { raw.string("id") ?? "" }
    var userId: String { raw.string("userId") ?? "" }
    var showId: String? { raw.string("showId") }
    var integralNum: String { raw.string("integralNumStr", "integralNum") ?? "0" }
    var message: String { raw.string("message") ?? "" }
    var giftName: String? { raw.string("giftName") }
    var luckyBoxName: String? { raw.string("luckyBoxName") }
    var createDate: String { raw.string("createDate", "createTime") ?? "" }
}

enum GuildRoomBillType: Int, CaseIterable {
    case all = 0
    case today = 1
    case thisWeek = 2
    case lastWeek = 3
    case thisMonth = 4
    case lastMonth = 5

    var title: String {
        switch self {
        case .all: return "全部"
        case .today: return "本日"
        case .thisWeek: return "本周"
        case .lastWeek: return "上周"
        case .thisMonth: return "本月"
        case .lastMonth: return "上月"
        }
    }
}

enum GuildExtraService {

    static func fetchRoomBills(roomId: String,
                               type: GuildRoomBillType,
                               page: Int = 1,
                               pageSize: Int = 10) async throws -> [GuildRoomBill] {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.GuildExtra.roomBills,
                method: .get,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("type", type.rawValue),
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        var rows: [GuildRoomBill] = []
        for item in result.items {
            let budgets = item.array("budgetList") ?? []
            if budgets.isEmpty {
                rows.append(GuildRoomBill(item))
            } else {
                rows.append(contentsOf: budgets.map(GuildRoomBill.init))
            }
        }
        return rows
    }

    static func giveCoin(unionId: String, toUserId: String, num: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.GuildExtra.giveCoin,
                method: .get,
                parameters: Endpoint.params(
                    ("unionId", unionId),
                    ("toUserId", toUserId),
                    ("num", num)
                )
            )
        )
    }
}
