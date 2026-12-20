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
}
