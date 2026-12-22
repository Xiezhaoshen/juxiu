import Foundation

/// 搜索结果里的用户。字段来自 `user/userList` 的 `FollowersFansVO`:
/// `id / nickname / avatar / sex / age / showId / signature / attentionStatus / isOnline`。
struct SearchUser: Equatable {
    let id: String
    let nickname: String
    let avatar: String?
    let showId: String?
    let sex: Int?
    let age: Int?
    let signature: String?
    let isOnline: Bool
    var attentionStatus: Int

    init(_ raw: JSONObject) {
        id = raw.string("id", "userId") ?? ""
        nickname = raw.string("nickname", "nickName", "userName") ?? "用户"
        avatar = raw.string("avatar", "image", "userImage", "headImg")
        showId = raw.string("showId", "show_id")
        sex = raw.int("sex")
        age = raw.int("age")
        signature = raw.string("signature")
        isOnline = (raw.int("isOnline", "is_online") ?? 0) == 1
        attentionStatus = raw.int("attentionStatus", "attention_status") ?? 0
    }

    /// 0 未关注 / 1 我关注了 TA / 2 TA 关注了我 / 3 互相关注。
    /// 安卓 `FriendAdapter` 把 0/1 都显示为「+关注」,2/3 显示为已关注。
    var isFollowing: Bool? {
        switch attentionStatus {
        case 0, 1: return false
        case 2, 3: return true
        default: return nil
        }
    }

    var followTitle: String {
        switch attentionStatus {
        case 2: return "已关注"
        case 3: return "互相关注"
        default: return "关注"
        }
    }

    /// 列表第二行:ID / 性别 / 年龄 / 在线状态。
    var subtitle: String {
        var parts: [String] = []
        if let showId, !showId.isEmpty { parts.append("ID \(showId)") }
        if let sex { parts.append(sex == 2 ? "女" : "男") }
        if let age { parts.append("\(age)岁") }
        if isOnline { parts.append("在线") }
        return parts.joined(separator: " · ")
    }

    mutating func setFollowing(_ following: Bool) {
        attentionStatus = following ? 2 : 0
    }
}
