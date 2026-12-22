import Foundation

extension API {
    enum GoodsShop {
        /// 商品中心列表(GET,pageNum/pageSize/type/dressType)。
        static let list = "goods/goods/goodsList"
    }
}

enum GoodsShopService {

    static func fetchHome() async throws -> [GoodsCategory] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Goods.home, method: .get),
            as: JSONArrayPayload.self
        )
        return payload.items.map(GoodsCategory.init)
    }

    static func fetchList(type: Int,
                          dressType: Int,
                          page: Int,
                          pageSize: Int = 10) async throws -> (items: [GoodsItem], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.GoodsShop.list,
                     method: .get,
                     parameters: Endpoint.params(
                        ("type", type),
                        ("dressType", dressType),
                        ("pageNum", page),
                        ("pageSize", pageSize)
                     )),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(GoodsItem.init), result.count)
    }

    static func buy(goodsId: String, priceId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Goods.buy,
                     method: .get,
                     parameters: Endpoint.params(
                        ("goodsId", goodsId),
                        ("priceId", priceId)
                     ))
        )
    }
}
