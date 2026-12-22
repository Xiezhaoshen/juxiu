import Foundation

extension API {
    enum Report {
        /// 举报原因列表(GET)。Android 的 `report/report-type/list` 后端不存在,
        /// 实际可用的是 `report/queryReportReason`。
        static let reasons = "report/queryReportReason"
        /// 提交举报(POST,`userId / reason / type / resourceId / content / image`)。
        static let submit = "report/report"
    }
}

enum ReportService {

    static func fetchReasons() async throws -> [ReportReason] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Report.reasons, method: .get),
            as: JSONArrayPayload.self
        )
        return payload.items.map(ReportReason.init)
    }

    static func submit(type: ReportTargetType,
                       userId: String,
                       resourceId: String?,
                       reasonId: String,
                       content: String,
                       imageURLs: [String]) async throws {
        let trimmedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if let message = ReportValidator.validate(reasonId: reasonId, content: trimmedContent) {
            throw APIError.business(code: -1, message: message)
        }
        var params: [String: String] = [
            "userId": userId,
            "reason": reasonId,
            "type": "\(type.rawValue)"
        ]
        if !trimmedContent.isEmpty { params["content"] = trimmedContent }
        if let resourceId, !resourceId.isEmpty { params["resourceId"] = resourceId }
        if !imageURLs.isEmpty { params["image"] = imageURLs.joined(separator: ",") }

        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Report.submit, parameters: params)
        )
    }
}
