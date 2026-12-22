import Foundation

extension API {
    /// 直播间心愿单(路径来自 `RestDirectSeedingController`)。
    enum Wish {
        /// 心愿单列表(POST,`directSeedingId`)。
        static let list = "direct/directSeeding/directGoodsWishList"
        /// 新增心愿单礼物(POST,`directSeedingId / goodsId / wishNum`)。
        static let add = "direct/directSeeding/addDirectGoodsWish"
        /// 删除心愿单礼物(POST,`directSeedingId / wishId`)。
        static let delete = "direct/directSeeding/delDirectGoodsWish"
    }
}

enum WishlistService {

    static func fetch(roomId: String, page: Int = 1, pageSize: Int = 50) async throws -> [WishItem] {
        guard !roomId.isEmpty else { throw WishlistError.invalidRoom }
        let result = try await APIClient.shared.request(
            Endpoint(path: API.Wish.list,
                     parameters: Endpoint.params(
                        ("directSeedingId", roomId),
                        ("pageNum", page),
                        ("pageSize", pageSize)
                     )),
            as: PageResult<JSONObject>.self
        )
        return result.items.map(WishItem.init)
    }

    static func add(roomId: String, goodsId: String, count: Int) async throws {
        guard !roomId.isEmpty else { throw WishlistError.invalidRoom }
        guard !goodsId.isEmpty else { throw WishlistError.invalidGift }
        if let error = WishlistValidator.validate(count: count) { throw error }
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Wish.add,
                     parameters: Endpoint.params(
                        ("directSeedingId", roomId),
                        ("goodsId", goodsId),
                        ("wishNum", count)
                     ))
        )
    }

    static func delete(roomId: String, wishId: String) async throws {
        guard !roomId.isEmpty else { throw WishlistError.invalidRoom }
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Wish.delete,
                     parameters: Endpoint.params(
                        ("directSeedingId", roomId),
                        ("wishId", wishId)
                     ))
        )
    }
}
