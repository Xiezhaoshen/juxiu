import Foundation

/// 动态发布校验。
///
/// 后端 `DynamicAdd` 的约束(取自 `@ApiModelProperty` 注释):
/// - `content` **必填**
/// - `type` 必填:1 图片 / 2 视频
/// - `images` 类型为图集时不能为空,**最多 9 张**
/// - `isPosition` 必填:0 不显示位置 / 1 显示
///
/// 注意 `images` 在后端是 `Object` 类型,实际存储是**逗号分隔的字符串** ——
/// 这个细节很重要:传数组会序列化失败,必须自己拼成 `a,b,c`。
enum DynamicComposeValidator {

    enum Problem: Equatable {
        case contentEmpty
        case contentTooLong(max: Int)
        case imagesEmpty
        case imagesTooMany(max: Int)

        var message: String {
            switch self {
            case .contentEmpty: return "说点什么吧"
            case let .contentTooLong(max): return "最多 \(max) 个字"
            case .imagesEmpty: return "请至少选择一张图片"
            case let .imagesTooMany(max): return "最多选择 \(max) 张图片"
            }
        }
    }

    /// 与后端注释一致:最多 9 张
    static let imageMax = 9
    /// 前端自定上限。后端没写文字上限,这里取一个常见值防止刷屏。
    static let contentMax = 500

    struct Draft {
        var content: String = ""
        var imageURLs: [String] = []
    }

    static func validate(_ draft: Draft) -> Problem? {
        let content = draft.content.trimmingCharacters(in: .whitespacesAndNewlines)

        if content.isEmpty { return .contentEmpty }
        if content.count > contentMax { return .contentTooLong(max: contentMax) }
        if draft.imageURLs.count > imageMax { return .imagesTooMany(max: imageMax) }
        if draft.imageURLs.isEmpty { return .imagesEmpty }

        return nil
    }

    /// 把图片地址拼成后端要的格式。
    ///
    /// 后端 `images` 是逗号分隔字符串,不是数组 —— 传数组会 400 或静默丢失。
    static func joinedImages(_ urls: [String]) -> String {
        urls
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ",")
    }

    /// 请求参数。与 `DynamicAdd` 字段一一对应。
    ///
    /// `isPosition` 固定传 0:定位需要用户授权,而位置信息对这个产品不是必需品,
    /// 少要一个权限能明显降低首次使用的摩擦。
    static func parameters(_ draft: Draft) -> [String: String] {
        Endpoint.params(
            ("type", 1),
            ("content", draft.content.trimmingCharacters(in: .whitespacesAndNewlines)),
            ("images", joinedImages(draft.imageURLs)),
            ("isPosition", 0)
        )
    }
}
