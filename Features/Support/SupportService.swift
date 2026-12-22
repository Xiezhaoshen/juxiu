import Foundation

// MARK: - 接口路径

extension API {

    /// 客服 / 帮助 / 反馈 / 隐私 / 黑名单相关的接口。
    ///
    /// 这些路径不在 `Endpoints.swift` 的公共常量里,按约定在本文件补充。
    /// 每一条都对照过现有后端(`zhongben-app`)的 Controller,而不是照抄
    /// Android 的 `SettingsRequestApi`:
    /// - `help/queryHelpList`  = `RestHelpController.queryHelpList`
    /// - `feedback/queryFeedbackType` = `RestFeedbackController.queryFeedbackType`
    /// - `feedback/addFeedback` = `RestFeedbackController.addFeedBack`
    /// - `feedback/queryFeedbackList` = `RestFeedbackController.queryFeedBackList`
    ///   (Android 旧的 `feedback/feedbackTypeCategory/feedbackHistoryList` 不存在)
    /// - `user/userShielding/*` = `RestUserShieldingController`
    /// - `config/queryByConfigGroup` = `RestConfigController.queryByConfigGroup`
    enum Support {
        /// 帮助中心(后端一次返回全部,没有分页)
        static let helpList = "help/queryHelpList"
        /// 联系我们(分组 configGroup=contactUs)
        static let contactGroup = "config/queryByConfigGroup"
        /// 反馈类型
        static let feedbackTypes = "feedback/queryFeedbackType"
        /// 提交反馈
        static let feedbackSubmit = "feedback/addFeedback"
        /// 我的反馈记录
        static let feedbackHistory = "feedback/queryFeedbackList"
        /// 黑名单列表(参数 nickname / pageNum / pageSize)
        static let blacklist = "user/userShielding/shieldingList"
        /// 解除拉黑
        static let removeBlacklist = "user/userShielding/remShielding"
        /// 添加拉黑
        static let addBlacklist = "user/userShielding/addShielding"
        /// 隐私开关读取
        static let privacyPower = "user/userPower/userPower"
        /// 隐私开关写入
        static let editPrivacyPower = "user/userPower/editPower"
    }
}

// MARK: - 服务

/// 客服 / 帮助 / 反馈 / 隐私 / 黑名单服务层。
enum SupportService {

    // MARK: 帮助

    /// 帮助中心列表。后端返回 `data: [HelpVO]`。
    static func fetchHelpList() async throws -> [SupportHelpItem] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Support.helpList, method: .get),
            as: JSONArrayPayload.self
        )
        return payload.items.map(SupportHelpItem.init)
    }

    // MARK: 客服 / 联系我们

    /// 联系我们配置。后端 `queryByConfigGroup` 返回 `data: { name: value }`。
    static func fetchContactInfo() async throws -> ContactInfo {
        let raw = try await APIClient.shared.request(
            Endpoint(
                path: API.Support.contactGroup,
                method: .get,
                parameters: Endpoint.params(("configGroup", "contactUs")),
                requiresAuth: false
            ),
            as: JSONObject.self
        )
        return ContactInfo(raw)
    }

    /// 平台客服账号。
    ///
    /// 复用公共配置接口 `API.Config.query`(GET `config/queryConfig`),
    /// 参数对齐 Android:`configGroup=platformKf`、`configName=platformKf`。
    static func fetchCustomerServiceAccount() async throws -> CustomerServiceAccount? {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.Config.query,
                method: .get,
                parameters: Endpoint.params(
                    ("configGroup", "platformKf"),
                    ("configName", "platformKf")
                ),
                requiresAuth: false
            ),
            as: JSONObject.self
        )
        guard let raw else { return nil }
        return CustomerServiceAccount(raw)
    }

    // MARK: 反馈

    /// 反馈类型。后端返回 `data: [FeedbackType]`。
    static func fetchFeedbackTypes() async throws -> [FeedbackTypeOption] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Support.feedbackTypes, method: .get, requiresAuth: false),
            as: JSONArrayPayload.self
        )
        return payload.items.map(FeedbackTypeOption.init)
    }

    /// 提交反馈。参数只有 `type / content / image`。
    static func submitFeedback(_ draft: FeedbackForm.Draft) async throws {
        if let problem = FeedbackForm.validate(draft) {
            throw APIError.business(code: -1, message: problem.message)
        }
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Support.feedbackSubmit,
                parameters: FeedbackForm.parameters(draft)
            )
        )
        Log.net("反馈已提交 类型=\(draft.typeId) 图片数=\(draft.imageURLs.count)")
    }

    /// 我的反馈记录。后端为分页信封 `{ rows, total }`。
    static func fetchFeedbackRecords(page: Int,
                                     pageSize: Int = 10) async throws -> (items: [FeedbackRecord], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.Support.feedbackHistory,
                method: .get,
                parameters: Endpoint.params(
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(FeedbackRecord.init), result.count)
    }

    // MARK: 黑名单

    /// 黑名单分页列表。
    static func fetchBlacklist(keyword: String,
                                page: Int,
                                pageSize: Int = 20) async throws -> (items: [BlacklistUser], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.Support.blacklist,
                method: .get,
                parameters: Endpoint.params(
                    ("nickname", keyword),
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(BlacklistUser.init), result.count)
    }

    /// 解除拉黑。后端参数 `shieldingUserId`。
    static func removeBlacklist(userId: String) async throws {
        guard !userId.isEmpty else {
            throw APIError.business(code: -1, message: "缺少用户 ID")
        }
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Support.removeBlacklist,
                parameters: Endpoint.params(("shieldingUserId", userId))
            )
        )
        Log.net("已解除拉黑 \(userId)")
    }

    /// 添加拉黑。后端参数 `shieldingUserId`,可选 `directId`(语聊房场景)。
    ///
    /// 当前黑名单页只做列表与解除;这个方法留给后续用户卡片/房间场景接线。
    static func addBlacklist(userId: String, directId: String? = nil) async throws {
        guard !userId.isEmpty else {
            throw APIError.business(code: -1, message: "缺少用户 ID")
        }
        var params = Endpoint.params(("shieldingUserId", userId))
        if let directId, !directId.isEmpty {
            params["directId"] = directId
        }
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Support.addBlacklist, parameters: params)
        )
        Log.net("已拉黑 \(userId)")
    }

    // MARK: 隐私

    /// 当前用户的隐私开关。
    ///
    /// 后端在用户还没有 `zb_user_power` 记录时可能返回空 data,
    /// 与 Android `ICallback<SettingInfoBean>(false)` 一样按「全默认」处理。
    static func fetchPrivacyPower() async throws -> PrivacyPower {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(path: API.Support.privacyPower, method: .get),
            as: JSONObject.self
        )
        return PrivacyPower(raw ?? JSONObject([:]))
    }

    /// 修改隐私开关。
    ///
    /// 一次可以传多个字段;后端 `BeanUtils.copyProperties` 只拷贝非空字段,
    /// 所以只提交变化的项不会覆盖其他项。
    static func updatePrivacyPower(_ changes: [PrivacyPower.Field: Bool]) async throws {
        guard !changes.isEmpty else { return }
        var params: [String: String] = [:]
        for (field, enabled) in changes {
            params[field.rawValue] = enabled ? "1" : "0"
        }
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Support.editPrivacyPower, parameters: params)
        )
    }
}
