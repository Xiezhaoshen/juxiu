import Foundation

extension API {
    /// 我的礼物(点亮 / 未点亮)。
    ///
    /// 路径逐条对照 `RestGoodsDonateController`:
    /// - `goods/goodsDonate/donateLightenGoodslist`(GET, `toUserId` + 分页)
    /// - `goods/goodsDonate/donateUnLightenGoodslist`(GET, `toUserId` + 分页)
    /// - `goods/goodsDonate/getLightenNum`(GET, `toUserId`)
    ///
    /// 注意:Android `MyGiftActivity` 的「我赠送的礼物」把 `type=2` 传给
    /// `donateLightenGoodslist`,但后端没有这个参数,也没有「我送出的礼物」接口。
    /// 所以这一块只实现后端真实支持的「收到的礼物」。
    enum MyGifts {
        static let lit = "goods/goodsDonate/donateLightenGoodslist"
        static let unlit = "goods/goodsDonate/donateUnLightenGoodslist"
        static let lightenNum = "goods/goodsDonate/getLightenNum"
    }
}

/// 点亮状态。对应 Android `UserGiftFragment.lightType`:
/// 0 已点亮,1 未点亮。
enum MyGiftKind: Int, CaseIterable {
    case lit = 0
    case unlit = 1

    var title: String {
        switch self {
        case .lit: return "已点亮"
        case .unlit: return "未点亮"
        }
    }

    var path: String {
        switch self {
        case .lit: return API.MyGifts.lit
        case .unlit: return API.MyGifts.unlit
        }
    }

    var emptyText: String {
        switch self {
        case .lit: return "还没有收到礼物"
        case .unlit: return "全部礼物都已点亮"
        }
    }
}

/// 点亮 / 未点亮数量,对应后端 `LightGoodsNumVo`。
struct MyGiftLightenCounts {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    init(litCount: Int, unlitCount: Int) {
        self.raw = JSONObject(["lightGoodsNum": litCount, "unLightGoodsNum": unlitCount])
    }

    var litCount: Int { raw.int("lightGoodsNum", "light_goods_num") ?? 0 }
    var unlitCount: Int { raw.int("unLightGoodsNum", "un_light_goods_num") ?? 0 }

    func count(for kind: MyGiftKind) -> Int {
        switch kind {
        case .lit: return litCount
        case .unlit: return unlitCount
        }
    }
}

/// 收到的礼物汇总行,对应后端 `DonateGoodsVo`。
///
/// 字段:`goodsId / goodsImage / goodsImageEffects / goodsName / goodsNum`。
/// `goodsNum` 在已点亮列表里是该礼物的累计数量;未点亮列表里后端固定返回 0。
struct MyGiftItem {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var goodsId: String { raw.string("goodsId", "id") ?? "" }
    var name: String { raw.string("goodsName", "name") ?? "礼物" }
    var image: String? { raw.string("goodsImage", "image", "icon") }
    var imageEffects: String? { raw.string("goodsImageEffects", "imageEffects") }
    var count: Int { raw.int("goodsNum", "num") ?? 0 }

    var countText: String {
        "x\(count)"
    }
}

/// 后端赠送记录接口的 `data` 可能是数组,也可能被包成 `{ rows: [...] }`。
struct MyGiftListPayload: Decodable {

    let items: [MyGiftItem]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if let array = try? container.decode([JSONObject].self) {
            items = array.map(MyGiftItem.init)
            return
        }
        if let object = try? container.decode(JSONObject.self) {
            let rows = object.array("rows", "list", "records", "goodsList")
                ?? object.object("data")?.array("rows", "list")
                ?? []
            items = rows.map(MyGiftItem.init)
            return
        }
        items = []
    }
}

/// 我的礼物服务。
enum MyGiftsService {

    /// 礼物列表分页参数。已点亮列表后端支持 `priceSort` / `numSort`,
    /// 当前 UI 不提供排序入口,不传这两个参数,由后端按默认顺序返回。
    static func parameters(toUserId: String, page: Int, pageSize: Int = 30) -> [String: String] {
        [
            "toUserId": toUserId,
            "pageNum": String(max(page, 1)),
            "pageSize": String(max(pageSize, 1))
        ]
    }

    static func fetch(kind: MyGiftKind,
                      toUserId: String,
                      page: Int,
                      pageSize: Int = 30) async throws -> [MyGiftItem] {
        // 后端这两个接口把 `List<DonateGoodsVo>` 直接放在 `data` 里。
        // 没有礼物时 `data` 会是空数组,而 `APIClient` 会把空数组归一化成 NSNull;
        // 所以这里用 requestOptional,空数据按没有礼物处理,不能当加载失败。
        let payload = try await APIClient.shared.requestOptional(
            Endpoint(
                path: kind.path,
                method: .get,
                parameters: parameters(toUserId: toUserId, page: page, pageSize: pageSize)
            ),
            as: MyGiftListPayload.self
        )
        return payload?.items ?? []
    }

    static func fetchLightenCounts(toUserId: String) async throws -> MyGiftLightenCounts {
        let raw = try await APIClient.shared.request(
            Endpoint(
                path: API.MyGifts.lightenNum,
                method: .get,
                parameters: Endpoint.params(("toUserId", toUserId))
            ),
            as: JSONObject.self
        )
        return MyGiftLightenCounts(raw)
    }
}
