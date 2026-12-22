import Foundation

/// 图片上传。
///
/// 后端接口:`common/fileUploadAli(file)`(multipart 单文件)。
/// 另有 `common/getCosStsSignature` 可走 COS 直传,但直传需要引入 COS SDK;
/// 先走服务端中转,简单且不增加依赖。
///
/// **为什么不复用 `APIClient`**:`APIClient` 只做表单(`x-www-form-urlencoded`)。
/// 为了加 multipart 去改它,会把风险扩散到所有已有请求上。
/// 这里独立实现一份,代价是重复了约 30 行信封解析 —— 在没有编译器的情况下,
/// 「少改一处已工作的代码」比「消除重复」更重要。
enum Uploader {

    enum UploadError: LocalizedError {
        case invalidResponse
        case emptyResult
        case server(String)

        var errorDescription: String? {
            switch self {
            case .invalidResponse: return "上传失败:响应格式异常"
            case .emptyResult: return "上传失败:未返回地址"
            case let .server(message): return message
            }
        }
    }

    /// 上传任意文件(图片/音频等),返回可访问的 URL 字符串。
    /// 后端 `common/fileUploadAli` 是通用的单文件 multipart 接口。
    static func uploadFile(_ data: Data,
                           fileName: String,
                           mimeType: String) async throws -> String {
        try await uploadImage(data, fileName: fileName, mimeType: mimeType)
    }

    /// 上传一张图片,返回可访问的 URL 字符串。
    static func uploadImage(_ data: Data,
                            fileName: String = "upload.jpg",
                            mimeType: String = "image/jpeg") async throws -> String {

        guard let url = URL(string: API.upload, relativeTo: AppConfig.apiBaseURL) else {
            throw UploadError.invalidResponse
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)",
                         forHTTPHeaderField: "Content-Type")
        request.setValue(AppConfig.clientTypeHeader, forHTTPHeaderField: "type")
        request.setValue(AppConfig.version, forHTTPHeaderField: "version")
        request.setValue(AppConfig.build, forHTTPHeaderField: "versionNum")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let token = TokenStore.shared.token, !token.isEmpty {
            request.setValue(token, forHTTPHeaderField: AppConfig.tokenHeaderName)
        }
        request.httpBody = multipartBody(data: data,
                                         fieldName: "file",
                                         fileName: fileName,
                                         mimeType: mimeType,
                                         boundary: boundary)

        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 60
        let session = URLSession(configuration: configuration)

        let (responseData, response) = try await session.data(for: request)

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw UploadError.server("上传失败(HTTP \(http.statusCode))")
        }

        // 与 APIClient 相同的信封:`{code, msg, data}`
        guard let object = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any] else {
            throw UploadError.invalidResponse
        }

        let code = (object["code"] as? Int) ?? Int((object["code"] as? String) ?? "") ?? -1
        guard code == AppConfig.successCode else {
            let message = (object["msg"] as? String) ?? "上传失败"
            throw UploadError.server(message)
        }

        return try extractURL(from: object["data"])
    }

    // MARK: - 解析

    /// `data` 可能是:
    /// - 字符串 URL
    /// - `{ "url": "..." }`
    /// - `["..."]`
    private static func extractURL(from payload: Any?) throws -> String {
        if let text = payload as? String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }

        if let dict = payload as? [String: Any] {
            for key in ["url", "path", "imageUrl", "src"] {
                if let value = dict[key] as? String, !value.isEmpty { return value }
            }
        }

        if let list = payload as? [Any], let first = list.first {
            return try extractURL(from: first)
        }

        throw UploadError.emptyResult
    }

    // MARK: - 构造 multipart

    private static func multipartBody(data: Data,
                                      fieldName: String,
                                      fileName: String,
                                      mimeType: String,
                                      boundary: String) -> Data {
        var body = Data()

        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append(
            "Content-Disposition: form-data; name=\"\(fieldName)\"; filename=\"\(fileName)\"\r\n"
                .data(using: .utf8)!
        )
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n".data(using: .utf8)!)
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        return body
    }
}
