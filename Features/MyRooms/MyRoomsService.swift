import Foundation

extension API {
    enum MyRoom {
        /// 我的房间列表(POST,pageNum/pageSize)。数据源:用户自己是房主的房间。
        static let list = "direct/directSeeding/directRecordList"
        /// 开播记录(POST,startTime/endTime/pageNum/pageSize)。
        static let broadcastRecords = "direct/directSeeding/broadcastRecord"
    }
}

enum MyRoomsService {

    static func fetchMyRooms(page: Int, pageSize: Int = 10) async throws -> (items: [RoomSummary], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.MyRoom.list,
                     parameters: Endpoint.params(
                        ("pageNum", page),
                        ("pageSize", pageSize)
                     )),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(RoomSummary.init), result.count)
    }

    static func fetchBroadcastRecords(startTime: String,
                                      endTime: String,
                                      page: Int,
                                      pageSize: Int = 10) async throws -> (items: [BroadcastRecordDay], total: Int) {
        var params: [String: String] = [
            "pageNum": "\(page)",
            "pageSize": "\(pageSize)"
        ]
        if !startTime.isEmpty { params["startTime"] = startTime }
        if !endTime.isEmpty { params["endTime"] = endTime }

        let result = try await APIClient.shared.request(
            Endpoint(path: API.MyRoom.broadcastRecords, parameters: params),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(BroadcastRecordDay.init), result.count)
    }
}
