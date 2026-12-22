import Foundation

extension API {
    enum RedPacket {
        /// 发送红包(POST,integralNum/quantity/countDown/directId/participation/口令字段)。
        static let send = "direct/directRedEnvelope/sendRedPacket"
        /// 当前房间红包列表(GET,`directId`)。
        static let list = "direct/directRedEnvelope/selectList"
        /// 抢红包(GET,`redEnvelopeId`)。
        static let grab = "direct/redEnvelopeRecord/getRedPacket"
        /// 红包领取记录(GET,`envelopeId`)。
        static let details = "direct/directRedEnvelope/packetDetails"
    }
}

enum RedPacketService {

    static func fetchList(roomId: String) async throws -> [RedPacket] {
        guard !roomId.isEmpty else { throw RedPacketError.invalidRoom }
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.RedPacket.list,
                     method: .get,
                     parameters: Endpoint.params(("directId", roomId))),
            as: JSONArrayPayload.self
        )
        return payload.items.map(RedPacket.init)
    }

    static func send(roomId: String, form: RedPacketForm) async throws {
        guard !roomId.isEmpty else { throw RedPacketError.invalidRoom }
        if let error = RedPacketValidator.validate(form) { throw error }

        var params: [String: String] = [
            "integralNum": String(format: "%.2f", form.amount),
            "quantity": "\(form.quantity)",
            "countDown": "\(form.countDown.rawValue)",
            "directId": roomId,
            "participation": "\(form.mode.rawValue)"
        ]
        if form.mode == .password {
            // 后端实体字段是 `command`(安卓发红包口令也传它;页面里显示为「口令」)。
            params["command"] = form.password
        }
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RedPacket.send, parameters: params)
        )
    }

    /// 红包领取记录。后端 `RedPacketResultBean.directRedEnvelopeList`。
    static func fetchDetails(envelopeId: String) async throws -> [RedPacketDetail] {
        let raw = try await APIClient.shared.request(
            Endpoint(
                path: API.RedPacket.details,
                method: .get,
                parameters: Endpoint.params(("envelopeId", envelopeId))
            ),
            as: JSONObject.self
        )
        let list = raw.array("directRedEnvelopeList", "list") ?? []
        return list.map(RedPacketDetail.init)
    }

    /// 抢红包。后端返回 `data` 为 Double 金额(`0` 表示已抢完/已过期)。
    static func grab(id: String) async throws -> Double {
        guard !id.isEmpty else { throw APIError.business(code: -1, message: "红包信息无效") }
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.RedPacket.grab,
                     method: .get,
                     parameters: Endpoint.params(("redEnvelopeId", id))),
            as: FlexibleDouble.self
        )
        return payload.value
    }
}
