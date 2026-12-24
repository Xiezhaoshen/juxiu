import Foundation

/// 开播服务。
///
/// 后端契约(实测自 `RestDirectSeedingController`):
/// - `POST direct/directSeeding/isLive`        直播中则返回直播编号,否则空
/// - `POST direct/directSeeding/release`       params: directTypeId, title, directBackdropId?, directTagsId?
/// - `POST direct/directSeeding/reopen`        params: directId
/// - `POST direct/directSeeding/getDirectShowId` 返回 8 位房间号
enum LivePublishService {

    /// 房型。枚举值与后端/安卓一致:`1 直播 / 2 音频 / 3 小窝 / 4 KTV`。
    enum RoomKind: Int, CaseIterable {
        case live = 1
        case audio = 2
        case nest = 3
        case ktv = 4

        var title: String {
            switch self {
            case .live: return "直播"
            case .audio: return "音频"
            case .nest: return "小窝"
            case .ktv: return "KTV"
            }
        }
    }

    /// 当前是否在播。返回直播编号,不在播返回 nil。
    ///
    /// 注意:`data` 在"在播"时是直播编号,"不在播"时可能是 null。
    /// 解析失败一律按「不在播」处理 —— 让用户能点开播,比卡在错误提示里好。
    static func currentLiveRoomId() async throws -> String? {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Live.isLive),
            as: JSONObject.self
        )
        let roomId = payload.string("id", "directId", "directSeedingId") ?? ""
        return roomId.isEmpty ? nil : roomId
    }

    /// 开播前校验。后端会检查实名/封禁/房间数上限等,不通过会返回 code != 1。
    static func judge(kind: RoomKind) async throws {
        _ = try await APIClient.shared.request(
            Endpoint(path: API.Live.releaseJudgment,
                     parameters: Endpoint.params(("directTypeId", String(kind.rawValue)))),
            as: JSONObject.self
        )
    }

    /// 创建房间(开播)。
    ///
    /// `release` 的 `image` / `title` / `directTypeId` 在线上 Swagger 里都是**必填**,
    /// 早先没传 `image` 会导致建房被后端拒绝。
    static func publish(title: String,
                        kind: RoomKind,
                        tagsId: String?,
                        image: String,
                        showId: String? = nil,
                        password: String? = nil) async throws -> String {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Live.release,
                     parameters: releaseParameters(title: title,
                                                   kind: kind,
                                                   tagsId: tagsId,
                                                   image: image,
                                                   showId: showId,
                                                   password: password)),
            as: JSONObject.self
        )
        let roomId = payload.string("id", "directId", "directSeedingId") ?? ""
        guard !roomId.isEmpty else {
            throw APIError.business(code: -1, message: "创建房间成功但没返回房间号")
        }
        return roomId
    }

    /// 建房的请求参数。抽成纯函数便于单测锁住必填项。
    static func releaseParameters(title: String,
                                  kind: RoomKind,
                                  tagsId: String?,
                                  image: String,
                                  showId: String? = nil,
                                  password: String? = nil) -> [String: String] {
        var parameters = Endpoint.params(
            ("directTypeId", String(kind.rawValue)),
            ("title", title),
            ("image", image),
            ("directTagsId", tagsId)
        )
        if let showId, !showId.isEmpty {
            parameters["directShowId"] = showId
        }
        if let password, !password.isEmpty {
            parameters["directPassword"] = password
        }
        return parameters
    }

    /// 重开上一次的房间(下播后再开,保留封面/标签)。
    static func reopen(roomId: String) async throws -> String {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Live.reopen,
                     parameters: Endpoint.params(("directId", roomId))),
            as: JSONObject.self
        )
        let newId = payload.string("id", "directId", "directSeedingId") ?? roomId
        return newId
    }
}
