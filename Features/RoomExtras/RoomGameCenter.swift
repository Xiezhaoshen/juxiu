import Foundation

extension API {

    /// 语聊房三方游戏(`trigonal/trigonalGame/*`)。
    enum RoomGameCenter {
        static let list = "trigonal/trigonalGame/list"
        static let rightList = "trigonal/trigonalGame/rightList"
        static let start = "trigonal/trigonalGame/startGame"
        static let stop = "trigonal/trigonalGame/stopGame"
        static let over = "trigonal/trigonalGame/overGame"
        static let wheatList = "trigonal/trigonalGame/gameParleyList"
        static let upWheat = "trigonal/trigonalGame/upGameWheat"
        static let downWheat = "trigonal/trigonalGame/downGameWheat"
        static let openWheat = "trigonal/trigonalGame/openGameWheat"
        static let shutWheat = "trigonal/trigonalGame/shutGameWheat"
    }
}

/// 游戏条目(`zb_trigonal_game` / Android `GameListBean`)。
struct TrigonalGameItem: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var gameId: String { raw.string("gameId") ?? "" }
    var name: String { raw.string("name", "gameName") ?? "游戏" }
    var iconURL: String? { raw.string("icon", "image") }
    var isTrigonal: Int { raw.int("isTrigonal") ?? 0 }
    var type: Int { raw.int("type") ?? 0 }
    var status: Int { raw.int("status") ?? 0 }
    var isAvailable: Bool { status == 0 }
}

/// 游戏麦位(`UserGameRoomVO`)。
struct GameWheatSeat: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var userId: String { raw.string("userId") ?? "" }
    var nickname: String { raw.string("nickname", "name", "userName") ?? "用户" }
    var avatar: String? { raw.string("avatar", "userAvatar") }
    var barleyNum: Int { raw.int("barleyNum") ?? 0 }
    var isOpen: Bool { raw.bool("isOpen", "open") ?? true }
}

enum RoomGameService {

    static func fetchGames(roomId: String) async throws -> [TrigonalGameItem] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.RoomGameCenter.list,
                method: .get,
                parameters: Endpoint.params(("directId", roomId))
            ),
            as: [JSONObject].self
        ) ?? []
        return items.map(TrigonalGameItem.init)
    }

    static func fetchRightGames() async throws -> [TrigonalGameItem] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(path: API.RoomGameCenter.rightList, method: .get),
            as: [JSONObject].self
        ) ?? []
        return items.map(TrigonalGameItem.init)
    }

    static func startGame(roomId: String, trigonalGameId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomGameCenter.start,
                method: .get,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("trigonalGameId", trigonalGameId)
                )
            )
        )
    }

    static func stopGame(roomId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomGameCenter.stop,
                method: .get,
                parameters: Endpoint.params(("directId", roomId))
            )
        )
    }

    static func overGame(roomId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomGameCenter.over,
                method: .post,
                parameters: Endpoint.params(("directId", roomId))
            )
        )
    }

    static func fetchWheat(roomId: String) async throws -> [GameWheatSeat] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.RoomGameCenter.wheatList,
                method: .get,
                parameters: Endpoint.params(("directId", roomId))
            ),
            as: [JSONObject].self
        ) ?? []
        return items.map(GameWheatSeat.init)
    }

    static func upWheat(roomId: String, barleyNum: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomGameCenter.upWheat,
                method: .get,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("barleyNum", barleyNum)
                )
            )
        )
    }

    static func downWheat(roomId: String, barleyNum: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomGameCenter.downWheat,
                method: .get,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("barleyNum", barleyNum)
                )
            )
        )
    }

    static func openWheat(roomId: String, barleyNum: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomGameCenter.openWheat,
                method: .get,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("barleyNum", barleyNum)
                )
            )
        )
    }

    static func shutWheat(roomId: String, barleyNum: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomGameCenter.shutWheat,
                method: .get,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("barleyNum", barleyNum)
                )
            )
        )
    }
}
