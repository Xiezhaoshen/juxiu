import Foundation

/// 公会流水 / 房间。接口路径均来自后端 `RestUnionController`:
/// - `union/union/unionRecordList` GET(unionId/type/dateType/pageNum/pageSize)
/// - 公会房间复用首页同款 `direct/directSeeding/chatList` + `unionId`
///   (安卓 `FamilyRoomListActivity` 也是用这个接口,而不是 `unionRoomList`)
enum GuildExtrasService {

    static func fetchIncomeRecords(unionId: String,
                                   type: GuildIncomeType,
                                   dateType: GuildIncomeDateType,
                                   page: Int,
                                   pageSize: Int = 20) async throws -> (items: [GuildIncomeDay], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.Guild.records,
                method: .get,
                parameters: Endpoint.params(
                    ("unionId", unionId),
                    ("type", type.rawValue),
                    ("dateType", dateType.rawValue),
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(GuildIncomeDay.init), result.count)
    }

    static func fetchRooms(unionId: String,
                           page: Int,
                           pageSize: Int = 10) async throws -> (items: [RoomSummary], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.Live.roomList,
                parameters: Endpoint.params(
                    ("unionId", unionId),
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(RoomSummary.init), result.count)
    }
}
