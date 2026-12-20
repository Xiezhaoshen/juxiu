import Foundation

/// 礼物分类 Tab。
///
/// 后端 `goods/goodsTab/tabList`,对应表 `zb_goods` 的 `type`
/// (1 礼物 / 2 座驾 / 3 装扮 / 4 靓号 / 5 铭牌 / 6 主页)。
struct GiftTab {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "tabId", "typeId") ?? "" }
    var name: String { raw.string("name", "tabName", "typeName") ?? "礼物" }
}

/// 礼物。
///
/// 对应表 `zb_goods`。动画字段有两个来源:
/// - `image` 静态图标
/// - `imageEffects` / `effectsMd5` **SVGA 或 VAP 动画资源地址**
///
/// Android 端用 `effects_md5` 做资源校验缓存,这里保留 URL 由 `GiftAnimator` 自行处理。
struct GiftItem {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    var id: String { raw.string("id", "goodsId") ?? "" }
    /// 背包记录 ID。背包送礼(`giveKnapsackGift`)与穿戴(`wearGoods`)用的都是它,
    /// **不是 `goodsId`** —— 这是本轮核对后端签名时发现的。
    var knapsackId: String { raw.string("knapsackId", "id", "goodsId") ?? "" }
    var name: String { raw.string("name", "goodsName") ?? "礼物" }
    var iconURL: String? { raw.string("image", "imageUrl", "icon") }
    /// 动画资源(SVGA / VAP),为空则只播放静态图
    var animationURL: String? { raw.string("imageEffects", "effects", "animationUrl", "svgaUrl") }
    /// 单价(金币)
    var price: Double { raw.double("price", "goodsPrice") ?? 0 }
    /// 是否是「背包礼物」(已拥有,直接消耗不扣金币)
    var isFromBag: Bool { raw.bool("isKnapsack", "fromBag") ?? false }
    /// 是否为周星/冠名等特殊礼物
    var isCycle: Bool { raw.bool("isCycle", "isWeekStar") ?? false }
    /// 空战/全服横幅类礼物(满送礼触发飘屏)
    var isBigGift: Bool { raw.bool("isBig", "isFullScreen") ?? (price >= 5000) }

    var priceText: String {
        "\(Int(price))"
    }
}

/// 一次送礼的结果。
struct GiftSendResult {
    let giftId: String
    let giftName: String
    let count: Int
    let totalValue: Double
}

/// 礼物面板的计费方式。
///
/// Android 端「连击」并不是真的连续请求 —— 用户在面板上选数量后一次性发,
/// 客户端再在本地把同款礼物聚合成连击横幅。这里保持同样的语义,
/// 避免出现「每点一次就扣一次钱」的资损风险。
enum GiftSendMode {
    /// 按数量发送(1 / 10 / 66 / 188 …)
    case quantity
    /// 背包礼物发送
    case bag
}
