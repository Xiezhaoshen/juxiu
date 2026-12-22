import Foundation

extension API {
    /// 房间常用语。路径和参数逐条对照安卓 `BaseRequestApi` + `LiveVideoPresenter`。
    enum RoomStockWord {
        static let list = "direct/directStockWord/stockList"
        static let add = "direct/directStockWord/addStock"
        static let update = "direct/directStockWord/editStock"
        static let delete = "direct/directStockWord/deleteStock"
    }
}

/// 常用语（`RoomStockListBean`）。
struct RoomStockWord: Equatable {
    let id: String
    let userId: String
    let word: String
    let createTime: String

    init(_ raw: JSONObject) {
        id = raw.string("id") ?? ""
        userId = raw.string("userId", "user_id") ?? ""
        word = raw.string("word") ?? ""
        createTime = raw.string("createTime", "create_time") ?? ""
    }

    init(id: String, userId: String = "", word: String, createTime: String = "") {
        self.id = id
        self.userId = userId
        self.word = word
        self.createTime = createTime
    }
}

/// 常用语表单校验。安卓端没有额外长度限制，这里只要求非空并去掉首尾空白。
enum RoomStockWordValidator {
    static func normalized(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

enum RoomStockWordService {

    static func fetch() async throws -> [RoomStockWord] {
        let rows = try await APIClient.shared.requestOptional(
            Endpoint(path: API.RoomStockWord.list, method: .get),
            as: [JSONObject].self
        ) ?? []
        return rows.map(RoomStockWord.init)
    }

    static func add(word: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomStockWord.add,
                method: .post,
                parameters: Endpoint.params(("word", word))
            )
        )
    }

    static func update(stockId: String, word: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomStockWord.update,
                method: .post,
                parameters: Endpoint.params(
                    ("stockId", stockId),
                    ("word", word)
                )
            )
        )
    }

    static func delete(stockId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomStockWord.delete,
                method: .post,
                parameters: Endpoint.params(("stockId", stockId))
            )
        )
    }
}
