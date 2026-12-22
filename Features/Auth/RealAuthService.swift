import Foundation

/// 人脸核身工单。后端 `faceRecognition` 返回的 `FaceVO`,用来启动腾讯慧眼 SDK。
struct FaceTicket: Equatable {
    let faceId: String
    let orderNo: String
    let nonce: String
    let sign: String
}

/// 实名认证服务。
///
/// 后端契约(读自 `RestUserCertificationController`):
/// - `POST user/userCertification/faceRecognition`
///     params: realName, cardNum, sex(1 男 / 2 女), phone
///     返回 `FaceVO { faceId, orderNo, nonce, sign }`
///     服务端同时校验:身份证必须 18 位、必须年满 18 岁
/// - `POST user/userCertification/recognitionResult`
///     params: orderNo, nonce
///     成功时把认证状态落库;失败返回 `code != 1`
enum RealAuthService {

    /// 第一步:提交资料,拿到核身工单。
    static func startVerification(realName: String,
                                  cardNum: String,
                                  sex: Int,
                                  phone: String) async throws -> FaceTicket {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Account.faceRecognition,
                     parameters: Endpoint.params(
                        ("realName", realName),
                        ("cardNum", cardNum),
                        ("sex", sex),
                        ("phone", phone)
                     )),
            as: JSONObject.self
        )

        let ticket = FaceTicket(
            faceId: payload.string("faceId") ?? "",
            orderNo: payload.string("orderNo") ?? "",
            nonce: payload.string("nonce") ?? "",
            sign: payload.string("sign") ?? ""
        )

        // 四个字段里 faceId / orderNo 是启动 SDK 的必填项,缺了就没法核身
        guard !ticket.faceId.isEmpty, !ticket.orderNo.isEmpty else {
            throw APIError.business(code: -1, message: "认证信息缺少 faceId / orderNo")
        }
        return ticket
    }

    /// 第二步:核身完成后回查结果并落库。
    /// 失败时后端返回 `code != 1`(如「认证失败！」),这里直接抛业务错误。
    static func confirm(orderNo: String, nonce: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Account.recognitionResult,
                     parameters: Endpoint.params(("orderNo", orderNo), ("nonce", nonce)))
        )
    }
}
