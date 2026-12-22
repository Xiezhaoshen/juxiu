import Foundation

/// 商品价格档(按天数计价)。`goods/goods/goodsHome` 的 `priceList`。
struct GoodsPriceOption: Equatable {
    let id: String
    let duration: Int
    let price: Double
    let oldPrice: Double

    init(_ raw: JSONObject) {
        id = raw.string("id") ?? ""
        duration = raw.int("duration") ?? 0
        price = raw.double("price") ?? 0
        oldPrice = raw.double("oldPrice", "old_price") ?? 0
    }

    init(id: String, duration: Int, price: Double, oldPrice: Double = 0) {
        self.id = id
        self.duration = duration
        self.price = price
        self.oldPrice = oldPrice
    }

    var title: String {
        duration > 0 ? "\(duration) 天" : "永久"
    }

    var priceText: String {
        "¥\(String(format: "%.2f", price))"
    }
}

/// 商品(装扮/座驾/铭牌等)。字段对齐 `GoodsVo`。
struct GoodsItem: Equatable {
    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id") ?? "" }
    var name: String { raw.string("name", "goodsName") ?? "商品" }
    var image: String? { raw.string("image", "imageUrl", "icon") }
    var imageEffects: String? { raw.string("imageEffects", "effects") }
    var type: Int { raw.int("type") ?? 3 }
    var dressType: Int { raw.int("dressType", "dress_type") ?? 0 }
    var price: Double { raw.double("price") ?? 0 }
    var charmNum: Double { raw.double("charmNum", "charm_num") ?? 0 }
    var isCycle: Bool { (raw.int("isCycle", "is_cycle") ?? 0) == 1 }
    var cycleDays: Int { raw.int("cycleTime", "cycle_time") ?? 0 }

    var priceList: [GoodsPriceOption] {
        (raw.array("priceList", "price_list") ?? []).map(GoodsPriceOption.init)
    }

    /// 最低价(无档位时用商品自身的 price)。
    var minimumPrice: Double {
        let options = priceList
        if options.isEmpty { return price }
        return options.map(\.price).min() ?? price
    }

    var priceText: String {
        "¥\(String(format: "%.2f", minimumPrice))"
    }

    var durationText: String {
        if !isCycle { return "永久" }
        if cycleDays > 0 { return "\(cycleDays) 天" }
        return "限时"
    }
}

/// 商品分类(`AllGoodsVo`):`goodsHome` 的每一组。
struct GoodsCategory: Equatable {
    let typeName: String
    let typeImage: String?
    let type: Int
    let dressType: Int
    let goods: [GoodsItem]

    init(_ raw: JSONObject) {
        typeName = raw.string("typeName", "name") ?? "商品"
        typeImage = raw.string("typeImage", "image")
        type = raw.int("type") ?? 0
        dressType = raw.int("dressType", "dress_type") ?? 0
        goods = (raw.array("goodsList", "goods_list") ?? []).map(GoodsItem.init)
    }

    init(typeName: String, type: Int, dressType: Int = 0, goods: [GoodsItem] = []) {
        self.typeName = typeName
        self.typeImage = nil
        self.type = type
        self.dressType = dressType
        self.goods = goods
    }
}
