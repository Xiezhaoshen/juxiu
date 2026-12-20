import Foundation

/// 创建公会的表单校验。
///
/// 后端 `UnionDTO` 的七个字段**全部标了 `required = true`**,
/// 但服务端没有 `@NotBlank` 之类的注解,所以真正拦得住的是客户端 ——
/// 一旦漏传,`saveUnion` 会写入一条名字为 null 的公会,后患无穷。
///
/// 校验规则刻意宽松(只挡明显无效的输入),因为服务端没有明确约束文档;
/// 严格于服务端会造成「客户端不放行、服务端其实能收」的困惑。
enum GuildFormValidator {

    enum Problem: Equatable {
        case nameEmpty
        case nameTooLong(max: Int)
        case linkmanEmpty
        case contactEmpty
        case introEmpty
        case introTooLong(max: Int)
        case anchorNumInvalid(min: Int, max: Int)
        case avatarMissing

        var message: String {
            switch self {
            case .nameEmpty: return "请填写公会名称"
            case let .nameTooLong(max): return "公会名称最多 \(max) 个字"
            case .linkmanEmpty: return "请填写联系人"
            case .contactEmpty: return "请填写联系方式"
            case .introEmpty: return "请填写公会简介"
            case let .introTooLong(max): return "简介最多 \(max) 个字"
            case let .anchorNumInvalid(min, max): return "主播人数应在 \(min)~\(max) 之间"
            case .avatarMissing: return "请上传公会头像"
            }
        }
    }

    static let nameMax = 20
    static let introMax = 200
    static let anchorMin = 1
    static let anchorMax = 10_000

    /// 公会类型(后端 `UnionDTO.type`:1 视频 / 2 音频)
    enum Kind: Int, CaseIterable {
        case video = 1
        case audio = 2

        var title: String {
            switch self {
            case .video: return "视频公会"
            case .audio: return "音频公会"
            }
        }
    }

    /// 表单数据。与 `UnionDTO` 字段一一对应。
    struct Form {
        var name: String = ""
        var avatar: String = ""
        var anchorNumText: String = ""
        var linkman: String = ""
        var contactWay: String = ""
        var intro: String = ""
        var kind: Kind = .video

        /// 主播人数的数字形式。非法时返回 nil。
        var anchorNum: Int? {
            Int(anchorNumText.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// 全量校验,返回第一个问题。
    static func validate(_ form: Form) -> Problem? {
        let name = form.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return .nameEmpty }
        if name.count > nameMax { return .nameTooLong(max: nameMax) }

        if form.avatar.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .avatarMissing
        }

        guard let anchors = form.anchorNum, anchors >= anchorMin, anchors <= anchorMax else {
            return .anchorNumInvalid(min: anchorMin, max: anchorMax)
        }

        if form.linkman.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .linkmanEmpty
        }
        if form.contactWay.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .contactEmpty
        }

        let intro = form.intro.trimmingCharacters(in: .whitespacesAndNewlines)
        if intro.isEmpty { return .introEmpty }
        if intro.count > introMax { return .introTooLong(max: introMax) }

        return nil
    }

    /// 转成请求参数。**只有在 `validate` 通过后才应调用。**
    static func parameters(_ form: Form) -> [String: String] {
        Endpoint.params(
            ("name", form.name.trimmingCharacters(in: .whitespacesAndNewlines)),
            ("avatar", form.avatar),
            ("anchorNum", form.anchorNum ?? 0),
            ("linkman", form.linkman.trimmingCharacters(in: .whitespacesAndNewlines)),
            ("contactWay", form.contactWay.trimmingCharacters(in: .whitespacesAndNewlines)),
            ("intro", form.intro.trimmingCharacters(in: .whitespacesAndNewlines)),
            ("type", form.kind.rawValue)
        )
    }
}
