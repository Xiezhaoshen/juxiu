import Foundation

// MARK: - 帮助中心

/// 帮助条目。
///
/// 后端 `RestHelpController.queryHelpList` → `HelpVO`:
/// `id / title / image / content`。
/// 注意:Android `HelpActivity` 用的 `help/help/page` 与 `help/queryHelpDetail`
/// 在这套后端里**不存在**;当前唯一可用的是 `help/queryHelpList`(一次返回全部)。
struct SupportHelpItem: Equatable {

    let id: String
    let title: String
    let content: String
    let image: String?

    init(_ raw: JSONObject) {
        id = raw.string("id") ?? ""
        title = raw.string("title", "name") ?? "帮助"
        content = raw.string("content", "url") ?? ""
        image = raw.string("image", "icon")
    }

}

// MARK: - 意见反馈

/// 反馈类型。
///
/// 后端 `GET feedback/queryFeedbackType` → `List<FeedbackType>`,
/// 字段:`id / name / sort / createTime`(按 sort 升序返回)。
struct FeedbackTypeOption: Equatable {

    let id: String
    let name: String

    init(_ raw: JSONObject) {
        id = raw.string("id") ?? ""
        name = raw.string("name", "title") ?? "其他"
    }
}

/// 反馈记录。
///
/// 后端 `GET feedback/queryFeedbackList` → `TableDataInfo<FeedbackVO>`:
/// `id / content / image / contactWay / type / typeName / createTime /
///  handleFlag / handleContent / nickname / showId / userId`。
///
/// Android 端旧路径 `feedback/feedbackTypeCategory/feedbackHistoryList`
/// 在本套后端不存在,这里改用后端实际提供的 `feedback/queryFeedbackList`。
struct FeedbackRecord: Equatable {

    let id: String
    let content: String
    let typeName: String
    let contactWay: String
    let createTime: String
    let handleFlag: Int
    let handleContent: String
    let imageURLs: [String]

    init(_ raw: JSONObject) {
        id = raw.string("id") ?? ""
        content = raw.string("content") ?? ""
        typeName = raw.string("typeName", "feedbackType", "type") ?? ""
        contactWay = raw.string("contactWay", "contact") ?? ""
        createTime = raw.string("createTime") ?? ""
        handleFlag = raw.int("handleFlag") ?? 0
        handleContent = raw.string("handleContent") ?? ""

        let joined = raw.string("image", "imgUrl") ?? ""
        imageURLs = joined
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// 后端 `handleFlag`: 1 已处理 / 0 未处理。
    var hasReply: Bool { handleFlag == 1 }
}

/// 反馈表单校验与参数拼装。
///
/// 参数逐条对齐后端 `FeedbackDTO`(只有 `type / content / image`):
/// - `type` 必填
/// - `content` 必填,Android 端限制 300 字
/// - `image` 为逗号分隔的图片地址,后端最多 6 张
///
/// Android 端的「联系方式」输入框在后端 DTO 里没有对应字段,发送会被静默丢弃,
/// 所以这里不提供该输入框,避免用户填了却没被保存。
enum FeedbackForm {

    static let contentMax = 300
    static let imageMax = 6

    enum Problem: Equatable {
        case typeMissing
        case contentEmpty
        case contentTooLong(max: Int)
        case imagesTooMany(max: Int)

        var message: String {
            switch self {
            case .typeMissing: return "请选择反馈类型"
            case .contentEmpty: return "请填写反馈内容"
            case let .contentTooLong(max): return "反馈内容最多 \(max) 字"
            case let .imagesTooMany(max): return "最多上传 \(max) 张图片"
            }
        }
    }

    struct Draft {
        var typeId: String = ""
        var content: String = ""
        var imageURLs: [String] = []
    }

    static func validate(_ draft: Draft) -> Problem? {
        if draft.typeId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .typeMissing
        }
        let content = draft.content.trimmingCharacters(in: .whitespacesAndNewlines)
        if content.isEmpty { return .contentEmpty }
        if content.count > contentMax { return .contentTooLong(max: contentMax) }
        if draft.imageURLs.count > imageMax { return .imagesTooMany(max: imageMax) }
        return nil
    }

    static func joinedImages(_ urls: [String]) -> String {
        urls
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ",")
    }

    /// 请求参数。只包含后端 `FeedbackDTO` 认识的字段。
    static func parameters(_ draft: Draft) -> [String: String] {
        var params = Endpoint.params(
            ("type", draft.typeId.trimmingCharacters(in: .whitespacesAndNewlines)),
            ("content", draft.content.trimmingCharacters(in: .whitespacesAndNewlines))
        )
        let images = joinedImages(draft.imageURLs)
        if !images.isEmpty {
            params["image"] = images
        }
        return params
    }
}

// MARK: - 黑名单

/// 黑名单用户。
///
/// 后端 `GET user/userShielding/shieldingList` → `UserShieldingVO`:
/// `userId / avatar / nickname / sex / age / signature / showId`。
struct BlacklistUser: Equatable {

    let userId: String
    let nickname: String
    let avatar: String?
    let showId: String?
    let sex: Int?

    init(_ raw: JSONObject) {
        userId = raw.string("userId", "id") ?? ""
        nickname = raw.string("nickname", "nickName") ?? "用户"
        avatar = raw.string("avatar", "image")
        showId = raw.string("showId", "show_id")
        sex = raw.int("sex")
    }

    /// Android `BlackListAdapter` 显示的是 `ID:showId`,没有靓号时退回用户 ID。
    var displayId: String {
        if let showId, !showId.isEmpty { return "ID:\(showId)" }
        return "ID:\(userId)"
    }

    /// Android 用男女图标;这里用同义字符,避免依赖图片资源。
    var genderSymbol: String { sex == 2 ? "♀" : "♂" }
}

// MARK: - 联系我们 / 在线客服

/// `config/queryByConfigGroup?configGroup=contactUs` 返回的键值对。
///
/// Android `ContactUsActivity` 读取的字段:
/// `website / email / addr / platformPhone / platformWx / workingHours`。
struct ContactInfo: Equatable {

    let website: String
    let email: String
    let addr: String
    let phone: String
    let wx: String
    let workingHours: String

    init(_ raw: JSONObject) {
        website = raw.string("website", "web") ?? ""
        email = raw.string("email") ?? ""
        addr = raw.string("addr", "address") ?? ""
        phone = raw.string("platformPhone", "phone") ?? ""
        wx = raw.string("platformWx", "wx") ?? ""
        workingHours = raw.string("workingHours", "workTime") ?? ""
    }

    init(website: String,
         email: String,
         addr: String,
         phone: String,
         wx: String,
         workingHours: String) {
        self.website = website
        self.email = email
        self.addr = addr
        self.phone = phone
        self.wx = wx
        self.workingHours = workingHours
    }

    var hasAnyValue: Bool {
        !website.isEmpty || !email.isEmpty || !addr.isEmpty
            || !phone.isEmpty || !wx.isEmpty || !workingHours.isEmpty
    }
}

/// 客服账号配置。
///
/// 后端 `config/queryConfig?configGroup=platformKf&configName=platformKf`
/// 返回 `ConfigVO`,取 `configValue` 作为 IM 客服账号。
/// Android 拿到后会打开 `TUIC2CChatActivity`;iOS 目前没有 TUIKit 会话页,
/// 所以这里只提供账号展示/复制,详见 `CustomerServiceViewController`。
struct CustomerServiceAccount: Equatable {

    let accountId: String
    let title: String

    init?(_ raw: JSONObject) {
        guard let account = raw.string("configValue", "value"), !account.isEmpty else {
            return nil
        }
        accountId = account
        title = raw.string("title", "configName") ?? "在线客服"
    }
}

// MARK: - 隐私设置

/// 当前用户隐私开关。
///
/// Android `PrivacySettingActivity` 的 `improveGet / improveSet` 在现有后端里
/// **没有实现**;后端当前实际提供的是更新的 `user/userPower/userPower` 与
/// `user/userPower/editPower`,字段 `isSite / isShieldEffects /
/// isShieldGiftEffects / isShieldEnterEffects / isShieldWholeStation / isCloseChat`。
/// 这里直接按后端实际字段建模,避免调用不存在的接口。
struct PrivacyPower: Equatable {

    /// 是否展示「私聊开关」入口(后端 `isShowCloseChat`)。
    let showsPrivateChatSwitch: Bool
    /// 1 表示关闭私聊(别人不能私信我)。
    let closeChat: Bool
    /// 1 表示展示位置;UI 上以「隐藏位置」反向展示。
    let siteVisible: Bool
    let shieldsAllEffects: Bool
    let shieldsGiftEffects: Bool
    let shieldsEnterEffects: Bool
    let shieldsWholeStation: Bool

    init(_ raw: JSONObject) {
        showsPrivateChatSwitch = (raw.int("isShowCloseChat") ?? 0) == 1
        closeChat = (raw.int("isCloseChat") ?? 0) == 1
        siteVisible = (raw.int("isSite") ?? 0) == 1
        shieldsAllEffects = (raw.int("isShieldEffects") ?? 0) == 1
        shieldsGiftEffects = (raw.int("isShieldGiftEffects") ?? 0) == 1
        shieldsEnterEffects = (raw.int("isShieldEnterEffects") ?? 0) == 1
        shieldsWholeStation = (raw.int("isShieldWholeStation") ?? 0) == 1
    }

    /// 提交给 `user/userPower/editPower` 的字段。
    enum Field: String, CaseIterable {
        case closeChat = "isCloseChat"
        case site = "isSite"
        case shieldAllEffects = "isShieldEffects"
        case shieldGiftEffects = "isShieldGiftEffects"
        case shieldEnterEffects = "isShieldEnterEffects"
        case shieldWholeStation = "isShieldWholeStation"
    }
}

// MARK: - 图片地址

/// 图片地址归一化。
///
/// 与 Android `BaseRequestApi.getImageUrl` 一致:以 `http` 开头原样使用,
/// 否则拼在 API 根地址后面。后端很多图片字段存的是相对路径。
enum SupportImageURL {

    static func resolve(_ path: String?) -> URL? {
        guard let path else { return nil }
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.lowercased().hasPrefix("http") {
            return URL(string: trimmed)
        }
        return URL(string: AppConfig.apiBaseURL.absoluteString + trimmed)
    }
}
