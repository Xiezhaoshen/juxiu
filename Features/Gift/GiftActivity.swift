import Foundation

extension API {
    enum GiftActivity {
        static let firstGoods = "goods/goodsFirst/firstGoodsList"
        static let sendNums = "goods/goodsSendNum/list"
        static let wealList = "goods/goodsWeal/goodsWealList"
        static let namingList = "goods/goodsNamingLog/namingListBy"
        static let giveLuckyBox = "goods/goodsLuckyBox/giveLuckyBox"
        static let bestApply = "goods/goods/bestApply"
        static let bestGiftVerify = "goods/goods/giveBestGiftVer"
    }
}

struct GiftFirstGoods: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var goodsId: String { raw.string("goodsId", "id") ?? "" }
    var name: String { raw.string("goodsName", "name") ?? "礼物" }
    var goodsNum: Int { raw.int("goodsNum") ?? 0 }
    var dayNum: Int { raw.int("dayNum") ?? 0 }
    var image: String? { raw.string("goodsImage", "image") }
}

struct GiftSendNumOption: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var id: String { raw.string("id") ?? "" }
    var num: Int { raw.int("num") ?? 0 }
}

struct GiftWealItem: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var id: String { raw.string("id") ?? "" }
    var goodsName: String { raw.string("goodsName", "name") ?? "礼物" }
    var gainGoodsName: String { raw.string("gainGoodsName", "name") ?? "" }
    var integralNum: String { raw.string("integralNum", "price") ?? "0" }
    var gainDayNum: Int { raw.int("gainDayNum") ?? 0 }
    var gainType: Int { raw.int("gainType") ?? 0 }
    var gainGoodsImage: String? { raw.string("gainGoodsImage", "gainImage") }
    var goodsImage: String? { raw.string("goodsImage", "image") }
}

struct GiftNamingLog: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var id: String { raw.string("id") ?? "" }
    var goodsName: String { raw.string("goodsName", "name") ?? "礼物" }
    var namingName: String { raw.string("namingName", "name") ?? "" }
    var startDate: String { raw.string("startDate") ?? "" }
    var endDate: String { raw.string("endDate") ?? "" }
}

struct BestGiftVerifyItem: Equatable {
    let raw: JSONObject
    init(_ raw: JSONObject) { self.raw = raw }
    var relationId: String { raw.string("relationId") ?? "" }
    var relationName: String { raw.string("relationName") ?? "" }
    var toUserId: String { raw.string("toUserId") ?? "" }
    var userId: String { raw.string("userId") ?? "" }
    var applyStatus: Int { raw.int("applyStatus") ?? 0 }
}

enum GiftActivityService {

    static func fetchFirstGoods() async throws -> [GiftFirstGoods] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(path: API.GiftActivity.firstGoods, method: .get),
            as: [JSONObject].self
        ) ?? []
        return items.map(GiftFirstGoods.init)
    }

    static func fetchSendNums() async throws -> [GiftSendNumOption] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(path: API.GiftActivity.sendNums, method: .get),
            as: [JSONObject].self
        ) ?? []
        return items.map(GiftSendNumOption.init)
    }

    static func fetchWeal(gainType: Int? = nil,
                          page: Int = 1,
                          pageSize: Int = 20) async throws -> [GiftWealItem] {
        var params: [String: String] = [
            "pageNum": "\(page)",
            "pageSize": "\(pageSize)"
        ]
        if let gainType { params["gainType"] = "\(gainType)" }
        let result = try await APIClient.shared.request(
            Endpoint(path: API.GiftActivity.wealList, method: .get, parameters: params),
            as: PageResult<JSONObject>.self
        )
        return result.items.map(GiftWealItem.init)
    }

    static func fetchNamingList(toUserId: String,
                                page: Int = 1,
                                pageSize: Int = 20) async throws -> [GiftNamingLog] {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.GiftActivity.namingList,
                method: .get,
                parameters: Endpoint.params(
                    ("toUserId", toUserId),
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return result.items.map(GiftNamingLog.init)
    }

    /// 购买幸运盒子(GET)。`othUserIds` 为收礼人。
    static func giveLuckyBox(roomId: String,
                             luckyBoxId: String,
                             count: Int,
                             toUserId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.GiftActivity.giveLuckyBox,
                method: .get,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("luckyBoxId", luckyBoxId),
                    ("luckyBoxNum", count),
                    ("othUserIds", toUserId)
                )
            )
        )
    }

    /// 申请 CP / 挚友(GET)。`type`:1 CP / 2 挚友。
    /// 房间外(关系页)调用时后端不要求 directId / pkId,只在有值时传。
    static func bestApply(goodsId: String,
                          goodsNum: Int,
                          toUserId: String,
                          relationId: String,
                          type: Int,
                          roomId: String? = nil,
                          pkId: String? = nil) async throws {
        var params: [String: String] = [
            "goodsId": goodsId,
            "goodsNum": "\(goodsNum)",
            "toUserId": toUserId,
            "relationId": relationId,
            "type": "\(type)"
        ]
        if let roomId, !roomId.isEmpty { params["directId"] = roomId }
        if let pkId, !pkId.isEmpty { params["pkId"] = pkId }
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.GiftActivity.bestApply, method: .get, parameters: params)
        )
    }

    /// 挚友礼物赠送校验(GET)。
    static func verifyBestGift(goodsId: String,
                               goodsNum: Int,
                               toUserIds: String) async throws -> [BestGiftVerifyItem] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.GiftActivity.bestGiftVerify,
                method: .get,
                parameters: Endpoint.params(
                    ("goodsId", goodsId),
                    ("goodsNum", goodsNum),
                    ("othUserIds", toUserIds)
                )
            ),
            as: [JSONObject].self
        ) ?? []
        return items.map(BestGiftVerifyItem.init)
    }
}
