import Foundation

/// 动态(广场帖子)。
///
/// 对应后端表 `zb_dynamic` 与接口 `dynamic/dynamic/list`。
///
/// 两个字段格式不干净,客户端必须兼容:
/// - `images`:建表是 `longtext`,可能是 JSON 数组、逗号分隔字符串,甚至是单个 URL
/// - `createTime`:时区与格式不统一(`yyyy-MM-dd HH:mm:ss` 为主)
struct DynamicPost {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "dynamicId") ?? "" }
    var userId: String { raw.string("userId", "user_id") ?? "" }
    var nickname: String { raw.string("nickname", "nickName", "userName") ?? "用户" }
    var avatar: String? { raw.string("userAvatar", "userImage", "avatar", "headImg") }
    var content: String { raw.string("content", "text") ?? "" }
    var createTime: String { raw.string("createTime", "create_time", "time") ?? "" }
    /// 1 图片 / 2 视频。
    var type: Int { raw.int("type") ?? 1 }
    var videoURL: String? {
        guard let value = raw.string("video", "videoUrl")?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty,
              value.hasPrefix("http") else { return nil }
        return value
    }
    var locationName: String? {
        let city = raw.string("cityName") ?? ""
        let district = raw.string("countyName") ?? ""
        let value = city + district
        return value.isEmpty ? nil : value
    }

    /// 图片地址列表。
    ///
    /// 三种存法都要能解析:JSON 数组 / 逗号分隔 / 单个地址。
    /// Android 端是在 Adapter 里直接 `split(",")` 的,遇到 JSON 数组会解析出
    /// `["http://..."]` 这种带引号的错误地址。
    var images: [String] {
        guard let value = raw.value("images", "image", "imageUrl"), !(value is NSNull) else {
            return []
        }

        if let list = value as? [String] {
            return list.compactMap(Self.cleanURL)
        }

        if let list = value as? [[String: Any]] {
            return list.compactMap { dict in
                Self.cleanURL((dict["url"] as? String) ?? (dict["src"] as? String))
            }
        }

        guard let text = value as? String else { return [] }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        // JSON 数组形态
        if trimmed.hasPrefix("["),
           let data = trimmed.data(using: .utf8),
           let array = try? JSONSerialization.jsonObject(with: data) as? [String] {
            return array.compactMap(Self.cleanURL)
        }

        // 逗号分隔形态
        return trimmed
            .split(whereSeparator: { $0 == "," || $0 == "，" })
            .compactMap { Self.cleanURL(String($0)) }
    }

    private static func cleanURL(_ raw: String?) -> String? {
        guard var value = raw?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        // 去掉 JSON 数组残留的引号与方括号
        value = value.trimmingCharacters(in: CharacterSet(charactersIn: "\"[]"))
        guard !value.isEmpty, value.hasPrefix("http") else { return nil }
        return value
    }

    // MARK: - 互动

    var likeCount: Int { raw.int("praiseNum", "likeNum", "praiseCount") ?? 0 }
    var commentCount: Int { raw.int("discussNum", "commentNum", "commentCount") ?? 0 }
    var isLiked: Bool { raw.bool("isPraise", "isLike", "liked") ?? false }
    /// 是否已关注作者
    var isFollowing: Bool { raw.bool("isAtt", "isAttention", "isFollow") ?? false }

    /// 点赞状态切换(乐观更新用):复制一份 raw,改 `isPraise` / `praiseNum`。
    func toggledLike() -> DynamicPost {
        var dict = raw.raw
        let target = !isLiked
        dict["isPraise"] = target ? 1 : 0
        dict["praiseNum"] = max(0, likeCount + (target ? 1 : -1))
        return DynamicPost(JSONObject(dict))
    }

    /// 关注状态切换(乐观更新用)。
    func toggledFollow() -> DynamicPost {
        var dict = raw.raw
        dict["isAtt"] = isFollowing ? 0 : 1
        return DynamicPost(JSONObject(dict))
    }

    // MARK: - 展示

    /// 相对时间。
    ///
    /// 做成静态纯函数(可注入 `now`)是为了能测 —— 时间格式化的 bug
    /// (比如「刚刚」和「1 分钟前」的边界、跨天错误)人工很难回归。
    static func relativeTime(from raw: String, now: Date = Date()) -> String {
        guard let date = parse(raw) else {
            // 解析不了就原样返回,至少不让用户看到空白
            return raw.isEmpty ? "" : raw
        }

        let interval = now.timeIntervalSince(date)

        if interval < 0 {
            // 服务端时钟略快于本地,别显示「-1 分钟前」
            return "刚刚"
        }
        if interval < 60 {
            return "刚刚"
        }
        if interval < 3600 {
            return "\(Int(interval / 60)) 分钟前"
        }
        if interval < 86_400 {
            return "\(Int(interval / 3600)) 小时前"
        }
        if interval < 86_400 * 7 {
            return "\(Int(interval / 86_400)) 天前"
        }
        if interval < 86_400 * 30 {
            return "\(Int(interval / (86_400 * 7))) 周前"
        }

        // 超过一个月直接给日期,「几个月前」没有信息量
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    var relativeTime: String { Self.relativeTime(from: createTime) }

    /// 安卓广场底部显示的是**完整时间戳**(`2026-12-04 16:05:21`),
    /// 不是「x 分钟前」。要跟安卓一致就用这个。
    var postedAt: String {
        createTime.isEmpty ? "" : createTime
    }

    /// 性别:1 男 / 2 女。安卓在昵称后跟 ♂ / ♀。
    var sex: Int { raw.int("sex") ?? 0 }

    static func parse(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current

        for format in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }
        return nil
    }
}
