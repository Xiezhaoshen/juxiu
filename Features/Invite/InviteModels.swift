import Foundation

/// 推广中心头部数据。后端 `user/userInvite/myInviteDetail` 返回 `InviteUserVo`
/// (继承 User,带邀请码/头像/昵称/手机号和累计/今日统计)。
/// 注意:后端要求当前用户已加入公会(`user_extend.union_id` 非空),否则返回失败。
struct InviteAccount: Equatable {
    let userId: String
    let nickname: String
    let avatar: String?
    let inviteCode: String
    let mobile: String?
    let showId: String?
    let inviteNum: Int
    let dayInviteNum: Int
    let inviteMoney: Double
    let dayInviteMoney: Double

    init(_ raw: JSONObject) {
        userId = raw.string("id", "userId") ?? ""
        nickname = raw.string("nickname", "nickName", "userName") ?? "用户"
        avatar = raw.string("avatar", "image", "userImage", "headImg")
        inviteCode = raw.string("inviteCode", "invite_code") ?? ""
        mobile = raw.string("mobile")
        showId = raw.string("showId", "show_id")
        inviteNum = raw.int("inviteNum", "invite_num") ?? 0
        dayInviteNum = raw.int("dayInviteNum", "day_invite_num") ?? 0
        inviteMoney = raw.double("inviteMoney", "invite_money") ?? 0
        dayInviteMoney = raw.double("dayInviteMoney", "day_invite_money") ?? 0
    }

    /// 与安卓 `InviteFriendNewActivity` 一致:
    /// `{host}share/h5/#/pages/register/index?code={mobile}&invite_code={inviteCode}`
    func shareURL(host: String = AppConfig.apiHost) -> URL? {
        let base = host.hasSuffix("/") ? host : host + "/"
        // 参数要拼在 # 之后(H5 的 hash 路由),不能用 URLComponents.queryItems,
        // 否则会被拼到 # 前面,打开后拿不到 code/invite_code。
        let allowed = CharacterSet.urlQueryAllowed
        let code = (mobile ?? inviteCode).addingPercentEncoding(withAllowedCharacters: allowed)
            ?? (mobile ?? inviteCode)
        let invite = inviteCode.addingPercentEncoding(withAllowedCharacters: allowed) ?? inviteCode
        return URL(string: "\(base)share/h5/#/pages/register/index?code=\(code)&invite_code=\(invite)")
    }
}

/// 邀请记录里的一行(人数/收入两种 tab 共用展示)。
struct InviteRecordRow: Equatable {
    let id: String
    let userId: String
    let userName: String
    let userAvatar: String?
    let userShowId: String?
    let userMobile: String?
    let createTime: String
    /// 人数 tab 显示邀请金额;收入 tab 显示该笔收入(星钻)。
    let amount: Double
}

/// 邀请列表接口一行(`user/userInvite/inviteUserList`,`UserInviteVo`)。
struct InviteUserRow: Equatable {
    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var userId: String { raw.string("userId", "inviteUserId") ?? "" }
    var userName: String { raw.string("userName", "nickname", "nickName") ?? "用户" }
    var userAvatar: String? { raw.string("userAvatar", "avatar", "image") }
    var userShowId: String? { raw.string("userShowId", "showId") }
    var userMobile: String? { raw.string("userMobileEncrypt", "mobile") }
    var inviteMoney: Double { raw.double("inviteMoney", "dayInviteMoney") ?? 0 }
    var createTime: String { raw.string("createTime", "create_time") ?? "" }

    var recordRow: InviteRecordRow {
        InviteRecordRow(id: id,
                        userId: userId,
                        userName: userName,
                        userAvatar: userAvatar,
                        userShowId: userShowId,
                        userMobile: userMobile,
                        createTime: createTime,
                        amount: inviteMoney)
    }
}

/// 推广收入一行(`user/userInvite/inviteIncomeList`,`IntegralBillVo`)。
struct InviteIncomeRow: Equatable {
    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var userId: String { raw.string("userId") ?? "" }
    var userName: String { raw.string("userName", "nickname", "nickName") ?? "用户" }
    var userAvatar: String? { raw.string("userAvatar", "avatar", "image") }
    var userShowId: String? { raw.string("userShowId", "showId") }
    var userMobile: String? { raw.string("userMobileEncrypt", "mobile") }
    var integralNum: Double { raw.double("integralNum", "integral_num") ?? 0 }
    var message: String { raw.string("message", "desc") ?? "" }
    var createTime: String { raw.string("createTime", "create_time") ?? "" }

    var recordRow: InviteRecordRow {
        InviteRecordRow(id: id,
                        userId: userId,
                        userName: userName,
                        userAvatar: userAvatar,
                        userShowId: userShowId,
                        userMobile: userMobile,
                        createTime: createTime,
                        amount: integralNum)
    }
}

/// 推广时间类型。`1 今日 / 2 累计`(后端 `inviteUserList` / `inviteIncomeList` 的 type)。
enum InviteTimeType: Int, CaseIterable {
    case today = 1
    case total = 2

    var title: String {
        switch self {
        case .today: return "今日"
        case .total: return "累计"
        }
    }
}

/// 推广中心 tab。
enum InviteTab: Int, CaseIterable {
    case users
    case income

    var title: String {
        switch self {
        case .users: return "我的邀请"
        case .income: return "账单明细"
        }
    }
}

/// 推广数字展示。金额保留两位小数,人数取整。
enum InviteFormatter {

    static func money(_ value: Double) -> String {
        String(format: "%.2f", value)
    }

    static func count(_ value: Int) -> String {
        "\(value)"
    }

    static func diamonds(_ value: Double) -> String {
        if value == value.rounded() { return String(format: "%.0f", value) }
        return String(format: "%.2f", value)
    }
}

/// 邀请码校验(客户端预检):非空、纯数字或字母、长度 4~16。
enum InviteCodeValidator {

    static func validate(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return "请输入邀请码" }
        guard (4...16).contains(value.count),
              value.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else {
            return "邀请码格式不正确"
        }
        return nil
    }
}
