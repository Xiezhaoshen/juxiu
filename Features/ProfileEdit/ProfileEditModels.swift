import Foundation

/// 资料编辑页的数据快照。
///
/// 数据来源:
/// - 我的资料:`user/userExtend/myUserCenter`(GET)
/// - 他人资料:`user/userExtend/otherUserCenter`(GET, `toUserId`)
///
/// 后端两个接口返回的都是平铺对象(UserCenterVo / UserDetailVo 继承 User),
/// 但线上旧版本可能把用户包在 `userVO` 里,所以仍按「多候选 key」读取。
struct ProfileEditInfo {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    /// 用户主体。保持宽松:包一层或不包一层都能解析。
    private var user: JSONObject {
        raw.object("userVO", "user", "userInfo", "userVo") ?? raw
    }

    /// 扩展信息。`myUserCenter` 目前是平铺的,这里只做兼容兜底。
    private var extend: JSONObject {
        raw.object("userExtend", "extend", "userExtendVO")
            ?? user.object("userExtend")
            ?? user
    }

    // MARK: - 基本资料

    var userId: String { user.string("id", "userId", "user_id") ?? "" }
    var nickname: String { user.string("nickname", "nickName", "userName") ?? "" }
    var avatar: String? { user.string("avatar", "image", "userImage", "headImg") }
    var showId: String? { user.string("showId", "show_id") }
    /// 1 男 / 2 女
    var sex: Int? { user.int("sex") }
    var signature: String? { user.string("signature", "sign", "userSign") }
    var birthday: String? { user.string("birthday") }

    // MARK: - 资料字段

    var stature: String? { extend.string("stature") }
    var weight: String? { extend.string("weight") }
    var speciality: String? { extend.string("speciality") }
    var provinceName: String? { extend.string("provinceName") }
    var cityName: String? { extend.string("cityName") }
    var countyName: String? { extend.string("countyName") }
    var detailedAddress: String? { extend.string("detailedAddress") }
    var longitude: String? { extend.string("longitude") }
    var dimensionality: String? { extend.string("dimensionality") }

    // MARK: - 标签 / 语音

    var interestTagIds: String? { extend.string("interestTagIds") }
    var interestTagNames: String? { extend.string("interestTagNames") }
    var voiceUrl: String? { extend.string("voiceUrl") }
    var voiceDuration: Int? { extend.int("voiceDuration") }

    var interestTagIdList: [String] {
        splitIds(interestTagIds)
    }

    // MARK: - 相册

    var imageList: [ProfileEditAlbumImage] {
        (raw.array("imageList") ?? user.array("imageList") ?? [])
            .map(ProfileEditAlbumImage.init)
    }

    // MARK: - 展示

    var displayName: String {
        let name = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "用户" : name
    }

    /// 待保存字段。
    ///
    /// 与后端 `RestUserExtendController.saveUserInfo(@Validated UserDTO dto)` 对齐:
    /// `avatar` / `signature` / `nickname` / `stature` / `weight` /
    /// `speciality` / `interestTagIds`。
    ///
    /// **空值不提交**:后端 `saveUserInfo` 用 `StringUtils.isNotBlank` 判断,
    /// 空字符串会被静默忽略,所以这里不制造「以为能清空」的假象。
    func saveParameters() -> [String: String] {
        ProfileEditInfo.saveParameters(
            nickname: nickname,
            avatar: avatar ?? "",
            signature: signature ?? "",
            stature: stature ?? "",
            weight: weight ?? "",
            speciality: speciality ?? "",
            interestTagIds: interestTagIdList
        )
    }

    static func saveParameters(nickname: String,
                               avatar: String,
                               signature: String,
                               stature: String,
                               weight: String,
                               speciality: String,
                               interestTagIds: [String]) -> [String: String] {
        var params: [String: String] = [:]
        let nick = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        if !nick.isEmpty { params["nickname"] = nick }
        if !avatar.isEmpty { params["avatar"] = avatar }
        let sign = signature.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sign.isEmpty { params["signature"] = sign }
        let height = stature.trimmingCharacters(in: .whitespacesAndNewlines)
        if !height.isEmpty { params["stature"] = height }
        let bodyWeight = weight.trimmingCharacters(in: .whitespacesAndNewlines)
        if !bodyWeight.isEmpty { params["weight"] = bodyWeight }
        let skill = speciality.trimmingCharacters(in: .whitespacesAndNewlines)
        if !skill.isEmpty { params["speciality"] = skill }
        let ids = interestTagIds
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !ids.isEmpty { params["interestTagIds"] = ids.joined(separator: ",") }
        return params
    }

    private func splitIds(_ text: String?) -> [String] {
        guard let text, !text.isEmpty else { return [] }
        return text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

// MARK: - 相册

/// `user/userImage/imageListBy` 返回的 `UserImage` 行。
struct ProfileEditAlbumImage: Equatable {

    let id: String
    let image: String

    init(id: String, image: String) {
        self.id = id
        self.image = image
    }

    init(_ raw: JSONObject) {
        id = raw.string("id", "imageId") ?? ""
        image = raw.string("image", "albumUrl", "url") ?? ""
    }
}

// MARK: - 标签

/// 标签选项。
///
/// 兴趣标签来自 `interest/interestTags/interestList` 的 `InterestTags`:
/// `id` + `tagName`。Android 的 `CharacterBean` 则是 `value` / `title` / `text`,
/// 两种字段都兼容,避免以后补接口时改模型。
struct ProfileEditTagOption: Equatable {

    let id: String
    let name: String

    init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    init(_ raw: JSONObject) {
        id = raw.string("value", "id") ?? ""
        name = raw.string("title", "tagName", "text", "name") ?? ""
    }

    var displayName: String {
        name.isEmpty ? id : name
    }
}

/// 标签页类型。Android `CharacterLabelActivity` 的 `type`:
/// 1 性格标签,2 兴趣标签,3 喜欢的声音。
enum ProfileEditTagKind: Int {
    case character = 1
    case interest = 2
    case favoriteSound = 3

    var title: String {
        switch self {
        case .character: return "性格标签"
        case .interest: return "兴趣标签"
        case .favoriteSound: return "喜欢的声音"
        }
    }

    var counterPrefix: String {
        switch self {
        case .character: return "性格标签"
        case .interest: return "兴趣标签"
        case .favoriteSound: return "声音标签"
        }
    }

    /// 后端的保存字段名(来自 Android `CharacterLabelActivity.editInfo`)。
    /// 目前只有兴趣标签对应的 `interestTagIds` 在 `UserDTO` 中存在。
    var saveField: String? {
        switch self {
        case .character: return "characterTag"
        case .interest: return "interestTagIds"
        case .favoriteSound: return "favoriteSoundTag"
        }
    }
}

// MARK: - 校验

/// 资料编辑的本地校验错误。
///
/// 说明:
/// - 昵称:Android `PersonalNameActivity` 只校验 `< 2`,
///   输入框 `bieNumMax=10`;`EditNameActivity` 的提示文案写的是 `2-8`。
///   这里采用「2~10」,与真正生效的输入控件/个人资料保存链路一致。
/// - 签名:`EditSignActivity` 的计数器上限是 60。
enum ProfileEditValidationError: Equatable {
    case nicknameEmpty
    case nicknameLength
    case signatureEmpty
    case signatureTooLong

    var message: String {
        switch self {
        case .nicknameEmpty:
            return "请输入昵称"
        case .nicknameLength:
            return "名字长度需为2-10个字符"
        case .signatureEmpty:
            return "请输入签名"
        case .signatureTooLong:
            return "签名最多60个字符"
        }
    }
}

enum ProfileEditValidator {

    static let nicknameMin = 2
    static let nicknameMax = 10
    static let signatureMax = 60

    static func nicknameError(_ text: String) -> ProfileEditValidationError? {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return .nicknameEmpty }
        if name.count < nicknameMin || name.count > nicknameMax { return .nicknameLength }
        return nil
    }

    static func signatureError(_ text: String) -> ProfileEditValidationError? {
        let sign = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if sign.isEmpty { return .signatureEmpty }
        if sign.count > signatureMax { return .signatureTooLong }
        return nil
    }
}
