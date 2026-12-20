import Foundation

/// 任意 JSON 值的可解码表示。
///
/// **为什么需要它**:Swift 的 `Decodable` 没有 `Any` 的等价物 ——
/// `container.decode([String: Any].self)` 会直接编译失败
/// (`Any` 不满足 `Decodable`)。所以用一个枚举承接,再转回 `[String: Any]`,
/// 供 `JSONObject` 的多候选读取使用。
enum JSONValue: Decodable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if container.decodeNil() {
            self = .null
            return
        }
        // 顺序有讲究:Bool 必须在 Number 之前尝试,
        // 否则 JSON 的 true/false 可能被当作数字。
        if let value = try? container.decode(Bool.self) {
            self = .bool(value)
            return
        }
        if let value = try? container.decode(Double.self) {
            self = .number(value)
            return
        }
        if let value = try? container.decode(String.self) {
            self = .string(value)
            return
        }
        if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
            return
        }
        if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
            return
        }
        throw DecodingError.dataCorruptedError(in: container,
                                               debugDescription: "无法识别的 JSON 值")
    }

    /// 转回 `Any`,供 `JSONObject` 的宽松读取使用。
    var anyValue: Any {
        switch self {
        case .null:
            return NSNull()
        case let .bool(value):
            return value
        case let .number(value):
            return value
        case let .string(value):
            return value
        case let .array(values):
            return values.map { $0.anyValue }
        case let .object(values):
            return values.mapValues { $0.anyValue }
        }
    }
}

/// 容错的 JSON 对象封装。
///
/// **为什么需要它**:这个后端的字段命名并不统一——
/// `UserVO` 里是 `userId`,老接口里是 `user_id`,
/// 房间对象里 `roomType` 和 `directType` 语义交叉;
/// 而 Android 端正是靠 `IMUtils.normalizeWheatBean` 这类「打补丁」方法在做归一化。
///
/// 在拿到真实报文之前盲写 `Decodable` 结构体,只要一个字段名猜错就整条解析失败。
/// P0 阶段先用这个「多候选 key」的对象承接,报文确认后再逐步替换成强类型 struct。
struct JSONObject: Decodable {

    let raw: [String: Any]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        // 经由 JSONValue 桥接:Swift 不允许直接 decode 到 [String: Any]
        if let object = try? container.decode([String: JSONValue].self) {
            raw = object.mapValues { $0.anyValue }
        } else {
            raw = [:]
        }
    }

    init(_ raw: [String: Any]) {
        self.raw = raw
    }

    // MARK: - 读取

    /// 按顺序尝试多个候选 key,返回第一个非空值。
    func value(_ keys: String...) -> Any? {
        for key in keys {
            if let value = raw[key], !(value is NSNull) {
                return value
            }
        }
        return nil
    }

    func string(_ keys: String...) -> String? {
        for key in keys {
            guard let value = raw[key], !(value is NSNull) else { continue }
            if let string = value as? String {
                let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            }
            if let number = value as? NSNumber {
                return number.stringValue
            }
        }
        return nil
    }

    func int(_ keys: String...) -> Int? {
        for key in keys {
            guard let value = raw[key], !(value is NSNull) else { continue }
            if let number = value as? NSNumber { return number.intValue }
            if let string = value as? String { return Int(string) }
        }
        return nil
    }

    func double(_ keys: String...) -> Double? {
        for key in keys {
            guard let value = raw[key], !(value is NSNull) else { continue }
            if let number = value as? NSNumber { return number.doubleValue }
            if let string = value as? String { return Double(string) }
        }
        return nil
    }

    func bool(_ keys: String...) -> Bool? {
        for key in keys {
            guard let value = raw[key], !(value is NSNull) else { continue }
            if let number = value as? NSNumber { return number.boolValue }
            if let string = value as? String { return ["1", "true", "yes"].contains(string.lowercased()) }
        }
        return nil
    }

    func object(_ keys: String...) -> JSONObject? {
        for key in keys {
            if let dict = raw[key] as? [String: Any] { return JSONObject(dict) }
        }
        return nil
    }

    func array(_ keys: String...) -> [JSONObject]? {
        for key in keys {
            if let list = raw[key] as? [[String: Any]] {
                return list.map(JSONObject.init)
            }
        }
        return nil
    }

    var isEmpty: Bool { raw.isEmpty }
}

/// 后端列表响应信封:`{ code, msg, rows: [...], total: n }`
struct PageResult<T: Decodable>: Decodable {
    let rows: [T]?
    let total: Int?
    /// 个别接口把结果包在 `data` 里再给 rows
    let data: PageResultInner<T>?

    struct PageResultInner<U: Decodable>: Decodable {
        let rows: [U]?
        let total: Int?
    }

    var items: [T] {
        rows ?? data?.rows ?? []
    }

    var count: Int {
        total ?? data?.total ?? items.count
    }
}

// MARK: - 房间列表项

/// 首页房间卡片。
///
/// 字段名做了多候选映射,依据是 Android `ChatRoomListBean` 与后端
/// `zb_direct_seeding` 的常见出参组合。
struct RoomSummary {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "roomId", "directId") ?? "" }
    var title: String { raw.string("title", "roomTitle", "name") ?? "直播间" }
    var cover: String? { raw.string("image", "cover", "imageUrl", "backdrop") }
    var anchorName: String { raw.string("nickname", "userName", "nickName", "userNickname") ?? "" }
    var anchorAvatar: String? { raw.string("userImage", "avatar", "headImg", "userAvatar") }
    var anchorId: String? { raw.string("userId", "user_id", "anchorId") }
    /// 1 视频直播 / 2 语音房 / …(见 Android `roomType` 枚举 1/2/3/4/7/8/99/100)
    var roomType: Int { raw.int("roomType", "directType", "type") ?? 1 }
    /// 0 直播中 / 1 已关闭 / 2 已解散
    var status: Int { raw.int("directStatus", "status") ?? 0 }
    var onlineCount: Int { raw.int("popularityNum", "onlineNum", "hotNum", "viewsNum") ?? 0 }
    var tagName: String? { raw.string("tagName", "directTagsName", "labelName") }
    var pullURL: String? { raw.string("livePullUrl", "pullUrl", "flvUrl", "playUrl") }

    var isLive: Bool { status == 0 }
}

// MARK: - 房间详情

struct RoomDetail {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "roomId", "directId") ?? "" }
    /// 主播用户 ID —— 拉流要按这个 userId 去 `startRemoteView`
    var anchorUserId: String { raw.string("userId", "user_id", "anchorUserId") ?? "" }
    var streamRoomId: String { raw.string("streamId", "streamRoomId", "roomNumber") ?? id }
    var title: String { raw.string("title", "roomTitle") ?? "" }
    var roomType: Int { raw.int("roomType", "directType") ?? 1 }
    var pullURL: String? { raw.string("livePullUrl", "pullUrl", "playUrl") }
    var pushURL: String? { raw.string("livePushUrl", "pushUrl") }
    var onlineCount: Int { raw.int("popularityNum", "onlineNum", "viewsNum") ?? 0 }
    var isLive: Bool { (raw.int("directStatus", "status") ?? 0) == 0 }

    /// 当前用户在房间里的身份。0 房主 / 1 管理 / 其他观众。
    /// 映射依据 Android `BlindCardiacAdapter` 的实测分支。
    var userIdentity: Int? { raw.int("userIdentity", "identity") }

    /// 房间所有者(主播)的 user id
    var ownerUserId: String? { raw.string("userId", "user_id", "anchorUserId") }
}
