import Foundation

/// 后端统一响应信封。
///
/// 对应 `com.zhongben.common.api.vo.RestResult`:
/// ```json
/// { "code": 1, "msg": "操作成功!", "time": "1700000000000", "data": { ... } }
/// ```
///
/// 注意后端 `code` 的类型并不稳定(有时 Int、有时 String),
/// 因此实际解析在 `APIClient` 里用 `JSONSerialization` 做容错后,
/// 再交给这里的 `Decodable` 结构。此类型主要用于类型约束与文档价值。
struct APIEnvelope<Payload: Decodable>: Decodable {
    let code: Int
    let msg: String?
    let time: String?
    let data: Payload?
}

/// 容错的整数解码:接受 `1` / `"1"` / `true`。
struct FlexibleInt: Decodable {

    let value: Int

    init(_ value: Int) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if let int = try? container.decode(Int.self) {
            value = int
            return
        }
        if let string = try? container.decode(String.self), let int = Int(string) {
            value = int
            return
        }
        if let bool = try? container.decode(Bool.self) {
            value = bool ? 1 : 0
            return
        }
        throw DecodingError.typeMismatch(
            Int.self,
            .init(codingPath: decoder.codingPath, debugDescription: "无法将值转换为 Int")
        )
    }
}

/// 后端有时把 `data` 返回成 `[]` 或 `""` 而不是 `null`,
/// Android 端在 `ICallback.onNext` 里用字符串替换打了补丁。
/// iOS 端改在解析层统一归一化,业务代码不再感知。
enum JSONNormalizer {

    static func sanitizeDataField(_ object: [String: Any]) -> [String: Any] {
        var result = object
        if let value = result["data"] {
            if let string = value as? String, string.isEmpty {
                result["data"] = NSNull()
            } else if let array = value as? [Any], array.isEmpty {
                result["data"] = NSNull()
            }
        }
        return result
    }
}
