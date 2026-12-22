import Foundation

extension API {

    /// 资质证明列表。
    enum Qualification {
        static let list = "qualification/qualification/list"
    }

    /// 随机昵称。
    enum RandomNickname {
        static let get = "random/randomNickname/getRandomNickname"
    }

    /// 对象存储直传签名(Android 上传用)。
    enum UploadSign {
        static let qcloud = "common/getQcloudSign"
        static let sts = "common/getStsSignature"
    }
}

/// 资质证明(`zb_qualification`)。
struct QualificationItem: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var name: String { raw.string("name", "title") ?? "资质证明" }
    var content: String { raw.string("content", "introduction") ?? "" }
    var sort: Int { raw.int("sort") ?? 0 }
}

enum QualificationService {

    static func fetchList(page: Int = 1, pageSize: Int = 50) async throws -> [QualificationItem] {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.Qualification.list,
                method: .get,
                parameters: Endpoint.params(
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return result.items.map(QualificationItem.init)
    }
}

enum RandomNicknameService {

    /// 随机昵称(`zb_random_nickname`)。
    static func fetch() async throws -> String {
        let raw = try await APIClient.shared.request(
            Endpoint(
                path: API.RandomNickname.get,
                method: .get,
                parameters: Endpoint.params(
                    ("pageNum", 1),
                    ("pageSize", 1)
                )
            ),
            as: JSONObject.self
        )
        return raw.string("nickname", "name", "content") ?? ""
    }
}

/// 对象存储直传签名。
///
/// iOS 上传当前统一走 `common/fileUploadAli` 服务端中转(见 `Uploader`),
/// 不需要直传 SDK;这两个接口保留给后续接入 COS / OSS 直传时使用。
enum UploadSignService {

    static func fetchQcloudSign() async throws -> JSONObject {
        try await APIClient.shared.request(
            Endpoint(path: API.UploadSign.qcloud, method: .post),
            as: JSONObject.self
        )
    }

    static func fetchStsSignature() async throws -> JSONObject {
        try await APIClient.shared.request(
            Endpoint(path: API.UploadSign.sts, method: .post),
            as: JSONObject.self
        )
    }
}
