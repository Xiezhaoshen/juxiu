import Foundation

/// 动态服务。
enum DynamicService {

    /// 发布动态。
    ///
    /// 后端 `save(DynamicAdd)`。图片需要**先上传拿到 URL**,再拼成逗号分隔字符串。
    static func publish(_ draft: DynamicComposeValidator.Draft) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Dynamic.publish,
                     parameters: DynamicComposeValidator.parameters(draft))
        )
        Log.net("动态已发布 图片数=\(draft.imageURLs.count)")
    }

    /// 删除动态。
    static func remove(id: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Dynamic.remove, parameters: Endpoint.params(("id", id)))
        )
    }

    /// 动态详情。`dynamic/dynamic/queryById`(GET,`id`)。
    ///
    /// 用于从互动消息 / 举报等只有 dynamicId 的入口进入详情页。
    static func fetchDetail(id: String) async throws -> DynamicPost {
        guard !id.isEmpty else {
            throw APIError.business(code: -1, message: "动态不存在")
        }
        let raw = try await APIClient.shared.request(
            Endpoint(path: API.Dynamic.detail,
                     method: .get,
                     parameters: Endpoint.params(("id", id))),
            as: JSONObject.self
        )
        return DynamicPost(raw)
    }

    /// 点赞 / 取消点赞。两个接口的入参名都是 `dynamicId`。
    static func setPraise(id: String, liked: Bool) async throws {
        guard !id.isEmpty else { return }
        try await APIClient.shared.requestVoid(
            Endpoint(path: liked ? API.Dynamic.like : API.Dynamic.unlike,
                     method: .get,
                     parameters: Endpoint.params(("dynamicId", id)))
        )
    }
}
