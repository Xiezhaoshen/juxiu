import Foundation

extension API {
    /// 修改靓号 / 爵位称号。
    ///
    /// 路径对照 Android `BaseRequestApi.URL_MODIFY_KING_NAME` 与后端
    /// `RestUserExtendController.setKingName`:`POST user/userExtend/setKingName`。
    /// 后端只收 `kingName` 一个参数;次数与权限由服务端再次校验。
    enum KingName {
        static let setKingName = "user/userExtend/setKingName"
    }
}

/// 修改称号的前置状态。
///
/// 拼装来源:
/// - `user/userExtend/myUserCenter` → 当前称号 `kingName`、当前爵位 `peerageId`
/// - `level/levelPeerage/myPeerageBuy` → `LevelPeerageVo` 的
///   `isKing`(是否有称号权限)、`isBuy`、`kingDegreeNum`(剩余修改次数)、`name`
///
/// Android 入口在 `UserNobilityFragment` 的编辑按钮:只有 `isKing == 1` 才显示,
/// 并把 `kingDegreeNum / name` 传给 `ModifyKingNameActivity`。后端 `setKingName`
/// 只校验 `kingDegreeNum > 0`,不再校验用户当前爵位,所以这里也以同一条件为准。
struct KingNameStatus {

    let currentKingName: String
    let titleName: String
    let remainingChanges: Int
    let hasKingPrivilege: Bool

    /// 只有拥有称号权益且还有剩余次数时才允许提交。
    var canEdit: Bool {
        hasKingPrivilege && remainingChanges > 0
    }

    var currentDisplay: String {
        currentKingName.isEmpty ? "未设置" : currentKingName
    }

    var tipsText: String {
        guard hasKingPrivilege else {
            return "当前账号没有可设置的称号权限，需开通对应爵位后才能修改。"
        }
        if remainingChanges <= 0 {
            return "免费修改次数已用尽，续费\(titleName)可获得 2 次机会。"
        }
        return "注：\(titleName)可免费修改 2 次称号，超出需续费\(titleName)称号"
    }

    /// 从用户中心与爵位列表解析状态。
    ///
    /// 优先匹配用户中心里的 `peerageId`,其次取已购买且带称号权限的爵位,
    /// 最后才退到任意带 `isKing == 1` 的爵位。这样即使后端列表里存在多个
    /// `isKing == 1` 的爵位,也不会把用户的当前爵位名显示错。
    static func resolve(center: JSONObject, peerages: [JSONObject]) -> KingNameStatus {
        let extend = center.object("userExtend", "extend") ?? center
        let currentName = extend.string("kingName") ?? ""
        let currentPeerageId = extend.string("peerageId") ?? ""

        let privileged = peerages.filter { ($0.int("isKing") ?? 0) == 1 }
        let owned = privileged.filter { ($0.int("isBuy") ?? 0) == 1 }

        let chosen = privileged.first { ($0.string("id") ?? "") == currentPeerageId && !currentPeerageId.isEmpty }
            ?? owned.first
            ?? privileged.first

        let remaining = chosen?.int("kingDegreeNum")
            ?? privileged.first.map { $0.int("kingDegreeNum") ?? 0 }
            ?? peerages.first.map { $0.int("kingDegreeNum") ?? 0 }
            ?? 0

        return KingNameStatus(
            currentKingName: currentName,
            titleName: chosen?.string("name") ?? "爵位",
            remainingChanges: remaining,
            hasKingPrivilege: !privileged.isEmpty
        )
    }
}

/// 称号校验。Android 输入框 `android:maxLength="4"` 且保存时只校验非空,
/// 这里把两处约束都落成显式规则,避免超长内容提交后才发现。
enum KingNameValidationError: Equatable {
    case empty
    case tooLong

    var message: String {
        switch self {
        case .empty: return "请输入称号"
        case .tooLong: return "称号最多 4 个字符"
        }
    }
}

enum KingNameValidator {

    static let maxLength = 4

    static func error(_ text: String) -> KingNameValidationError? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .empty }
        if trimmed.count > maxLength { return .tooLong }
        return nil
    }

    static func normalized(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum KingNameService {

    /// 拉取当前称号与可修改次数。
    static func fetchStatus() async throws -> KingNameStatus {
        let center = try await APIClient.shared.request(
            Endpoint(path: API.Account.userCenter, method: .get),
            as: JSONObject.self
        )
        // `myPeerageBuy` 的 data 是数组;空数组会被 APIClient 归一化成 NSNull。
        let peerages = try await APIClient.shared.requestOptional(
            Endpoint(path: API.Level.myPeerage, method: .get),
            as: [JSONObject].self
        ) ?? []
        return KingNameStatus.resolve(center: center, peerages: peerages)
    }

    static func save(_ kingName: String) async throws {
        let name = KingNameValidator.normalized(kingName)
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.KingName.setKingName,
                parameters: Endpoint.params(("kingName", name))
            )
        )
    }
}
