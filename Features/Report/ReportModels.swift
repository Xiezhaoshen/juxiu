import Foundation

/// 举报类型(后端 `ReportDTO.type`):1 用户 / 2 房间 / 3 动态 / 4 私聊。
enum ReportTargetType: Int {
    case user = 1
    case room = 2
    case dynamic = 3
    case chat = 4

    var title: String {
        switch self {
        case .user: return "用户"
        case .room: return "房间"
        case .dynamic: return "动态"
        case .chat: return "私聊"
        }
    }
}

/// 举报原因(`queryReportReason`,字段 `id / name / sort`)。
struct ReportReason: Equatable {
    let id: String
    let name: String

    init(_ raw: JSONObject) {
        id = raw.string("id", "reasonId") ?? ""
        name = raw.string("name", "reasonName", "content") ?? "其他"
    }
}

/// 举报表单校验。
enum ReportValidator {

    static let maxImages = 4
    static let maxContent = 300

    static func validate(reasonId: String?, content: String) -> String? {
        guard let reasonId, !reasonId.isEmpty else { return "请选择举报原因" }
        if content.count > maxContent { return "补充说明不能超过 \(maxContent) 字" }
        return nil
    }
}
