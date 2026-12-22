import Foundation

extension API {
    /// 资料编辑 / 相册 / 语音介绍。
    ///
    /// 路径逐条对照后端 Controller:
    /// - `RestUserExtendController`:`saveUserInfo` / `setVoiceUrl` / `removeVoiceUrl`
    /// - `RestUserImageController`:`imageListBy` / `add` / `removeImage`
    /// - `RestInterestTagsController`:`interestList`
    ///
    /// 注意:
    /// - `imageListBy` 的参数是 **`toUserId`**,不是 Android 侧的 `homeUserId`;
    ///   服务端签名只有 `toUserId`。
    /// - `userImage/add` 服务端只认 `image`,不认 Android 传的 `type`。
    /// - `user/queryCharacterTag` / `user/queryFavoriteSoundTag` 在后端不存在,
    ///   所以不在这里声明,避免调用 404。
    enum ProfileEdit {
        /// 保存资料 → `UserDTO`(昵称/头像/签名/身高/体重/擅长/兴趣标签等)
        static let saveUserInfo = "user/userExtend/saveUserInfo"
        /// 保存语音介绍 → `voiceUrl` + `voiceDuration`(秒)
        static let voiceSet = "user/userExtend/setVoiceUrl"
        /// 删除语音介绍
        static let voiceRemove = "user/userExtend/removeVoiceUrl"
        /// 指定用户相册 → `toUserId` + 分页
        static let albumList = "user/userImage/imageListBy"
        /// 添加相册照片 → `image`
        static let albumAdd = "user/userImage/add"
        /// 删除相册照片 → `imageId`
        static let albumRemove = "user/userImage/removeImage"
        /// 兴趣标签列表(分页)
        static let interestTags = "interest/interestTags/interestList"
    }
}

enum ProfileEditService {

    // MARK: - 我的资料

    /// 我的个人中心。
    ///
    /// 复用公共常量 `API.Account.userCenter`,别的页面也在用。
    static func fetchMyInfo() async throws -> ProfileEditInfo {
        let raw = try await APIClient.shared.request(
            Endpoint(path: API.Account.userCenter, method: .get),
            as: JSONObject.self
        )
        return ProfileEditInfo(raw)
    }

    /// 保存资料。参数键必须来自 `UserDTO`,不能多传服务端不认的键。
    static func saveInfo(_ parameters: [String: String]) async throws {
        guard !parameters.isEmpty else { return }
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.ProfileEdit.saveUserInfo, parameters: parameters)
        )
    }

    static func updateNickname(_ nickname: String) async throws {
        let name = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        try await saveInfo(["nickname": name])
    }

    static func updateSignature(_ signature: String) async throws {
        let sign = signature.trimmingCharacters(in: .whitespacesAndNewlines)
        try await saveInfo(["signature": sign])
    }

    // MARK: - 语音介绍

    static func setVoice(url: String, duration: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.ProfileEdit.voiceSet,
                parameters: Endpoint.params(
                    ("voiceUrl", url),
                    ("voiceDuration", duration)
                )
            )
        )
    }

    static func removeVoice() async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.ProfileEdit.voiceRemove)
        )
    }

    // MARK: - 相册

    static func fetchAlbum(userId: String,
                           page: Int = 1,
                           pageSize: Int = 30) async throws -> [ProfileEditAlbumImage] {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.ProfileEdit.albumList,
                method: .get,
                parameters: Endpoint.params(
                    ("toUserId", userId),
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return result.items.map(ProfileEditAlbumImage.init)
    }

    static func addAlbum(image: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.ProfileEdit.albumAdd,
                parameters: Endpoint.params(("image", image))
            )
        )
    }

    static func removeAlbum(imageId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.ProfileEdit.albumRemove,
                parameters: Endpoint.params(("imageId", imageId))
            )
        )
    }

    // MARK: - 标签

    /// 兴趣标签。
    ///
    /// Android 走的是 `user/queryInterestTag`,但后端没有这个路径;
    /// 实际存在的是 `interest/interestTags/interestList`(GET,分页)。
    /// 保存时写 `interestTagIds`(`UserDTO`),而不是 Android 旧代码里的 `interestTag`。
    static func fetchInterestTags() async throws -> [ProfileEditTagOption] {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.ProfileEdit.interestTags,
                method: .get,
                parameters: Endpoint.params(
                    ("pageNum", 1),
                    ("pageSize", 99)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return result.items.map(ProfileEditTagOption.init).filter { !$0.id.isEmpty }
    }

    static func saveInterestTagIds(_ ids: [String]) async throws {
        let cleaned = ids.filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { return }
        try await saveInfo(["interestTagIds": cleaned.joined(separator: ",")])
    }

    // MARK: - 上传

    /// 复用现有 `Uploader`(`common/fileUploadAli`,字段名 `file`)。
    ///
    /// `Uploader` 虽然叫 `uploadImage`,但只做通用的 multipart 单文件上传;
    /// 语音(.m4a)同样走这里,避免再复制一份网络实现。
    static func uploadFile(data: Data,
                           fileName: String,
                           mimeType: String) async throws -> String {
        try await Uploader.uploadImage(data, fileName: fileName, mimeType: mimeType)
    }

    static func uploadImage(_ data: Data,
                            fileName: String = "avatar.jpg") async throws -> String {
        try await uploadFile(data: data, fileName: fileName, mimeType: "image/jpeg")
    }
}
