import Foundation

/// 社交列表里的用户。
///
/// 字段对齐后端 `FollowersFansVO`(关注/粉丝/互关好友列表)与
/// `UserVisitVo`(访客列表);两者都继承 `User`:
/// `id / nickname / avatar / showId / sex / signature / attentionStatus / isOnline`。
struct SocialUser: Equatable {

    let id: String
    let nickname: String
    let avatar: String?
    let showId: String?
    let sex: Int?
    let signature: String?
    let isOnline: Bool
    let visitNum: Int?
    let visitTime: String?
    /// 后端:0 无关系,1 对方关注了你,2 你关注了对方,3 互相关注。
    var attentionStatus: Int

    init(_ raw: JSONObject) {
        id = raw.string("id", "userId", "user_id") ?? ""
        nickname = raw.string("nickname", "nickName", "userName") ?? "用户"
        avatar = raw.string("avatar", "image", "userImage", "headImg")
        showId = raw.string("showId", "show_id")
        sex = raw.int("sex")
        signature = raw.string("signature")
        isOnline = (raw.int("isOnline", "is_online") ?? 0) == 1
        visitNum = raw.int("visitNum", "visit_num")
        visitTime = raw.string("visitTime", "visit_time")
        attentionStatus = raw.int("attentionStatus", "attention_status") ?? 0
    }

    var isFollowing: Bool {
        attentionStatus == 2 || attentionStatus == 3
    }

    /// Android `MyAttentionAdapter` 的按钮文案:
    /// 0/1 -> 关注;2 -> 取消关注;3 -> 互相关注。
    var followButtonTitle: String {
        switch attentionStatus {
        case 2: return "取消关注"
        case 3: return "互相关注"
        default: return "关注"
        }
    }

    var subtitle: String {
        var parts: [String] = []
        if let showId, !showId.isEmpty { parts.append("ID \(showId)") }
        if let sex {
            if sex == 1 { parts.append("男") } else if sex == 2 { parts.append("女") }
        }
        if isOnline { parts.append("在线") }
        if let signature, !signature.isEmpty, parts.isEmpty {
            parts.append(signature)
        }
        return parts.joined(separator: " · ")
    }

    /// Android `MyAttentionActivity` 的互关状态迁移:
    /// - 关注:0 -> 2,1 -> 3
    /// - 取关:2 -> 0,3 -> 1
    mutating func setFollowing(_ following: Bool) {
        if following {
            attentionStatus = attentionStatus == 1 ? 3 : 2
        } else if attentionStatus == 3 {
            attentionStatus = 1
        } else {
            attentionStatus = 0
        }
    }
}

// MARK: - 关注 / 粉丝列表模式

enum SocialAttentionMode {
    case following
    case fans
}

// MARK: - 他人主页

/// `user/userExtend/otherUserCenter`(GET, `toUserId`) 的数据快照。
///
/// 后端 `UserDetailVo` 继承 `User`,字段是平铺的;`isAtt` 是关注状态:
/// 0 未关注,1 已关注(注意和 `attentionStatus` 的四态枚举不同)。
struct SocialProfileSnapshot {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    private var user: JSONObject {
        raw.object("userVO", "user", "userInfo", "userVo") ?? raw
    }

    private var extend: JSONObject {
        raw.object("userExtend", "extend") ?? user
    }

    var userId: String { user.string("id", "userId", "user_id") ?? "" }
    var nickname: String { user.string("nickname", "nickName", "userName") ?? "用户" }
    var avatar: String? { user.string("avatar", "image", "userImage", "headImg") }
    var showId: String? { user.string("showId", "show_id") }
    var isPretty: Bool { (user.int("isPretty") ?? 0) == 1 }
    var sex: Int? { user.int("sex") }
    var age: Int? { user.int("age") }
    var signature: String? { user.string("signature") }
    var birthday: String? { user.string("birthday") }
    var starSign: String? { extend.string("starSign") }
    var provinceName: String? { extend.string("provinceName") }
    var stature: String? { extend.string("stature") }
    var weight: String? { extend.string("weight") }
    var speciality: String? { extend.string("speciality") }
    var interestTagNames: String? { extend.string("interestTagNames") }
    var unionName: String? { extend.string("unionName") }
    var nameplateName: String? { extend.string("nameplateName") }
    var kingName: String? { extend.string("kingName") }
    var voiceUrl: String? { extend.string("voiceUrl") }
    var voiceDuration: Int? { extend.int("voiceDuration") }
    var directId: String? { extend.string("directId") }
    var homePageImage: String? { extend.string("homePageImage") }

    var attentionNum: Int { user.int("attentionNum", "attentionCount") ?? 0 }
    var fansNum: Int { user.int("fansNum", "followerNum") ?? 0 }
    var visitorNum: Int { user.int("visitorNum", "visitorCount") ?? 0 }
    var isAtt: Bool { (user.int("isAtt") ?? 0) == 1 }
    var isShielding: Bool { (user.int("isShielding") ?? 0) == 1 }

    var interestTags: [String] {
        guard let text = interestTagNames, !text.isEmpty else { return [] }
        return text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// 昵称或 ID 的展示。靓号优先展示「靓号」。
    var idText: String {
        let value = showId ?? userId
        return "\(isPretty ? "靓号" : "ID")：\(value)"
    }

    var sexText: String? {
        switch sex {
        case 1: return "男"
        case 2: return "女"
        default: return nil
        }
    }
}

// MARK: - 挚友 / 拍拍

/// `bestFriendBy` 里的其他挚友项(`UserBestFriendVo`):`userId` 是好友 ID。
struct BestFriendRelation: Equatable {

    /// 关系记录 ID(`zb_user_relation.id`),赠送挚友礼物时需要作为 `relationId`。
    let relationId: String
    let userId: String
    let userName: String
    let userAvatar: String?
    let userSex: Int?
    let dayNum: Int?
    let grade: Int?
    let relationName: String?

    init(_ raw: JSONObject) {
        relationId = raw.string("relationId", "id") ?? ""
        userId = raw.string("userId", "toUserId") ?? ""
        userName = raw.string("userName", "nickname") ?? "用户"
        userAvatar = raw.string("userAvatar", "avatar")
        userSex = raw.int("userSex", "sex")
        dayNum = raw.int("dayNum")
        grade = raw.int("grade")
        relationName = raw.string("relationName")
    }

    var subtitle: String {
        var parts: [String] = []
        if let grade { parts.append("Lv.\(grade)") }
        if let relationName, !relationName.isEmpty { parts.append(relationName) }
        if let dayNum { parts.append("一起\(dayNum)天") }
        return parts.joined(separator: " · ")
    }
}

/// `bestFriendBy` 返回的挚友关系卡。
struct BestFriendSnapshot {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var leftUserId: String { raw.string("leftUserId") ?? "" }
    var leftUserName: String { raw.string("leftUserName") ?? "用户" }
    var leftUserAvatar: String? { raw.string("leftUserAvatar") }
    var rightUserId: String? { raw.string("rightUserId") }
    var rightUserName: String? { raw.string("rightUserName") }
    var rightUserAvatar: String? { raw.string("rightUserAvatar") }
    var dayNum: Int? { raw.int("dayNum") }
    var grade: Int? { raw.int("grade") }
    var friendNum: Int { raw.int("friendNum") ?? 0 }

    var friends: [BestFriendRelation] {
        (raw.array("friendList") ?? []).map(BestFriendRelation.init)
    }

    var hasPartner: Bool {
        guard let rightUserId else { return false }
        return !rightUserId.isEmpty
    }

    var partnerSummary: String {
        guard hasPartner else { return "虚位以待" }
        var parts: [String] = []
        if let grade { parts.append("Lv.\(grade) CP") }
        if let dayNum { parts.append("相伴\(dayNum)天") }
        return parts.joined(separator: " · ")
    }
}

/// 挚友解除状态(`RelieveDeatil`)。
struct BestFriendRelieveStatus: Equatable {

    let status: Int
    let surplusDuration: String?
    let createTime: String?

    init(_ raw: JSONObject) {
        status = raw.int("status") ?? 0
        surplusDuration = raw.string("surplusDuration")
        createTime = raw.string("createTime")
    }

    var canRelieve: Bool { status == 1 }
    var canCancelRelieve: Bool { status == 2 }
}

/// 拍拍 / 牵手关系项。
///
/// `UserPatVo` / `UserHandVo` 继承的关系实体里 `userId` 是主页归属者,
/// `toUserId` 才是对方,所以这里优先取 `toUserId`。
struct SocialPatRelation: Equatable {

    let toUserId: String
    let userName: String
    let userAvatar: String?
    let userSex: Int?
    let relationName: String?
    let dayNum: Int?
    let integralNum: String?
    let expireTime: String?

    init(_ raw: JSONObject) {
        toUserId = raw.string("toUserId", "userId") ?? ""
        userName = raw.string("userName", "nickname") ?? "用户"
        userAvatar = raw.string("userAvatar", "avatar")
        userSex = raw.int("userSex", "sex")
        relationName = raw.string("relationName")
        dayNum = raw.int("dayNum")
        integralNum = raw.string("integralNum")
        expireTime = raw.string("expireTime")
    }

    var subtitle: String {
        var parts: [String] = []
        if let relationName, !relationName.isEmpty { parts.append(relationName) }
        if let dayNum { parts.append("相伴\(dayNum)天") }
        if let integralNum, !integralNum.isEmpty { parts.append("\(integralNum)星币") }
        if let expireTime, !expireTime.isEmpty { parts.append("\(expireTime)到期") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - 挚友申请

enum FriendApplyListType: Int {
    /// 我收到的
    case received = 1
    /// 我发出的
    case sent = 2
}

/// `user/userExtend/friendApplyList` 的 `UserBestFriendApplyVO`。
struct FriendApplyItem: Equatable {

    let id: String
    let userId: String
    let toUserId: String
    /// 关系类型:1 CP,2 其他挚友(来自 `UserBestFriend.type`)
    let relationType: Int
    let relationName: String?
    let goodsName: String?
    let goodsImage: String?
    let userName: String
    let userAvatar: String?
    let userSex: Int?
    let createTime: String?
    /// 0 申请中,1 已同意,2 已拒绝
    var applyStatus: Int

    init(_ raw: JSONObject) {
        id = raw.string("id") ?? ""
        userId = raw.string("userId") ?? ""
        toUserId = raw.string("toUserId") ?? ""
        relationType = raw.int("type") ?? 0
        relationName = raw.string("relationName")
        goodsName = raw.string("goodsName")
        goodsImage = raw.string("goodsImage")
        userName = raw.string("userName", "nickname") ?? "用户"
        userAvatar = raw.string("userAvatar", "avatar")
        userSex = raw.int("userSex", "sex")
        createTime = raw.string("createTime")
        applyStatus = raw.int("applyStatus") ?? 0
    }

    var relationDisplayName: String {
        if relationType == 1 { return "CP" }
        let name = relationName ?? ""
        return name.isEmpty ? "挚友" : name
    }

    var statusText: String {
        switch applyStatus {
        case 0: return "等待同意"
        case 1: return "已接受"
        case 2: return "已拒绝"
        default: return ""
        }
    }

    var isPending: Bool { applyStatus == 0 }

    /// 对方 ID:收到的申请是申请人 `userId`,发出的申请是接收方 `toUserId`。
    func counterpartId(for listType: FriendApplyListType) -> String {
        listType == .received ? userId : toUserId
    }

    func inviteText(for listType: FriendApplyListType) -> String {
        switch listType {
        case .received:
            return "邀请您成为\(relationDisplayName)"
        case .sent:
            return "邀请Ta成为\(relationDisplayName)"
        }
    }
}
