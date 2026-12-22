import Foundation

extension API {
    enum Search {
        /// 搜索用户(后端 `RestUserController.userList`,GET)。
        /// 房间搜索复用 `API.Live.roomList` -> `direct/directSeeding/chatList`(POST)。
        static let users = "user/userList"
    }
}

/// 搜索服务。对应安卓 `SearchRoomFragment`:
/// - type=1 房间: `POST direct/directSeeding/chatList` + keywords
/// - type=2 用户: `GET user/userList` + keywords
enum SearchService {

    static func searchRooms(keyword: String,
                            page: Int,
                            pageSize: Int = 10) async throws -> (items: [RoomSummary], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.Live.roomList,
                parameters: Endpoint.params(
                    ("pageNum", page),
                    ("pageSize", pageSize),
                    ("keywords", keyword)
                ),
                requiresAuth: AuthManager.shared.isLoggedIn
            ),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(RoomSummary.init), result.count)
    }

    static func searchUsers(keyword: String,
                            page: Int,
                            pageSize: Int = 10) async throws -> (items: [SearchUser], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.Search.users,
                method: .get,
                parameters: Endpoint.params(
                    ("pageNum", page),
                    ("pageSize", pageSize),
                    ("keywords", keyword)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(SearchUser.init), result.count)
    }
}
