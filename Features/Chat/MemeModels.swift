import Foundation

extension API {
    /// 自定义表情包(`zb_meme`)。
    enum Meme {
        static let list = "meme/meme/list"
        static let add = "meme/meme/addMeme"
        static let delete = "meme/meme/deleteBatch"
    }
}

/// 表情包条目。
struct MemeItem: Equatable {
    let id: String
    let name: String
    let image: String
    let type: Int

    init(_ raw: JSONObject) {
        id = raw.string("id") ?? ""
        name = raw.string("name") ?? ""
        image = raw.string("image", "url") ?? ""
        type = raw.int("type") ?? 0
    }

    var imageURL: URL? {
        guard let url = URL(string: image), url.scheme != nil else { return nil }
        return url
    }
}

enum MemeService {

    /// 表情包列表。安卓 `NewFaceView` / `SendTalkPop` 用 `type = 1`。
    static func fetch(type: Int = 1) async throws -> [MemeItem] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.Meme.list,
                method: .get,
                parameters: Endpoint.params(("type", type))
            ),
            as: [JSONObject].self
        ) ?? []
        return items.map(MemeItem.init)
    }

    static func add(name: String, image: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Meme.add,
                method: .post,
                parameters: Endpoint.params(
                    ("name", name),
                    ("image", image)
                )
            )
        )
    }

    static func delete(ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Meme.delete,
                method: .post,
                parameters: Endpoint.params(("ids", ids.joined(separator: ",")))
            )
        )
    }
}
