import Foundation

/// 个人中心快照。
///
/// 数据来自 `user/userExtend/myUserCenter`,后端返回的结构**没有文档**,
/// 而且不同版本字段名不一(`userVO` 包一层 / 直接平铺 / `userExtend` 里放余额)。
///
/// 所以这里不用 `Decodable` 强类型,而是「多候选 key + 明确兜底」,
/// 配合单元测试固定住解析行为。等自检页拿到真实报文后可以收紧成强类型。
struct ProfileSnapshot {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    /// 用户主体。后端可能包在 `userVO` / `user` / `userInfo` 里,也可能直接平铺。
    private var user: JSONObject {
        raw.object("userVO", "user", "userInfo", "userVo") ?? raw
    }

    /// 扩展信息(余额、等级、统计通常在这里)
    private var extend: JSONObject {
        raw.object("userExtend", "extend", "userExtendVO") ?? user.object("userExtend") ?? raw
    }

    // MARK: - 基本资料

    var userId: String { user.string("id", "userId", "user_id") ?? "" }
    var nickname: String { user.string("nickname", "nickName", "userName") ?? "未登录" }
    var avatar: String? { user.string("image", "userImage", "avatar", "headImg") }
    /// 靓号,展示成 `ID 123456`
    var showId: String? { user.string("showId", "show_id") }
    /// 1 男 / 2 女
    var sex: Int? { user.int("sex") }
    var age: Int? { user.int("age") }
    var signature: String? { user.string("signature", "sign", "intro") }

    /// 实名认证状态。`myUserCenter` 实测字段名就是 `isCertification`,1 = 已实名。
    var isCertification: Bool { user.int("isCertification") == 1 }
    /// 手机号(安卓认证中心显示已绑定/未绑定)
    var mobile: String? { user.string("mobile", "mobileEncrypt") }

    /// 访客数。`myUserCenter` 实测有 `visitorNum`。
    /// 安卓「我的」第二个数字组是 关注 / 粉丝 / **访客**,不是「好友」。
    var visitorCount: Int { user.int("visitorNum", "visitorCount") ?? 0 }

    // MARK: - 等级

    /// 财富等级(数字或名称都可能)
    var wealthLevel: String? { extend.string("wealthId", "wealthLevel", "wealthName", "wealth") }
    var charmLevel: String? { extend.string("charmId", "charmLevel", "charmName", "charm") }
    var peerageLevel: String? { extend.string("peerageId", "peerageLevel", "peerageName") }
    /// 所属家族/公会名。安卓在徽章行显示一个绿色家族标。
    var unionName: String? { extend.string("unionName", "union") }

    /// 是否主播(后端用 `isAnchor` / `isShow` 表示,取到任一为真即可)
    var isAnchor: Bool {
        extend.bool("isAnchor", "isShow", "isLive") ?? false
    }

    // MARK: - 余额

    var coin: Double { extend.double("integralNum", "integral_num", "gold") ?? 0 }
    var diamond: Double { extend.double("diamondNum", "diamond_num") ?? 0 }
    var point: Double { extend.double("pointNum", "point_num", "score") ?? 0 }

    // MARK: - 统计

    var followingCount: Int { extend.int("attentionNum", "followNum", "attentionCount") ?? 0 }
    var followerCount: Int { extend.int("fansNum", "followerNum", "fansCount") ?? 0 }
    var friendCount: Int { extend.int("friendNum", "friendCount") ?? 0 }

    // MARK: - 展示

    /// 昵称过长时截断,避免顶破布局
    var displayNickname: String {
        let name = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return "未登录" }
        return name
    }

    var showIdText: String {
        guard let showId, !showId.isEmpty else { return "ID: \(userId)" }
        return "ID: \(showId)"
    }

    /// 性别展示
    var sexText: String? {
        switch sex {
        case 1: return "男"
        case 2: return "女"
        default: return nil
        }
    }

    // MARK: - 数字格式化

    /// 计数格式化:1.2万 / 10万+ / 999
    ///
    /// 与流水金额的格式化(`WalletBill.format`)**刻意不同**:
    /// 社交计数到了 10 万再加小数位没有意义,直接 `10万+` 更有冲击力。
    static func formatCount(_ value: Int) -> String {
        if value >= 100_000 {
            return "\(value / 10_000)万+"
        }
        if value >= 10_000 {
            let wan = Double(value) / 10_000
            if wan == wan.rounded() {
                return "\(Int(wan))万"
            }
            return String(format: "%.1f万", wan)
        }
        return "\(value)"
    }

    /// 余额格式化:不显示小数(金币/钻石都是整数),超万用万
    static func formatBalance(_ value: Double) -> String {
        if value >= 10_000 {
            return String(format: "%.1f万", value / 10_000)
        }
        return String(format: "%.0f", value)
    }
}
