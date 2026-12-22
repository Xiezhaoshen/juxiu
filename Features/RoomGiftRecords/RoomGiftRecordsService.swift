import Foundation

extension API {
    enum RoomGift {
        /// 直播间送礼列表(POST,`directSeedingId / pageNum / pageSize`)。
        static let list = "direct/directSeeding/directSendGiftList"
    }
}

enum RoomGiftRecordsService {

    static func fetch(roomId: String, page: Int, pageSize: Int = 10) async throws -> (items: [RoomGiftRecord], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.RoomGift.list,
                     parameters: Endpoint.params(
                        ("directSeedingId", roomId),
                        ("pageNum", page),
                        ("pageSize", pageSize)
                     )),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(RoomGiftRecord.init), result.count)
    }
}
