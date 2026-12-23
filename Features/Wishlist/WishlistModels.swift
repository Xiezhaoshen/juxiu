import Foundation

/// 直播间心愿单礼物。后端 `DirectGoodsWishVO`:
/// `id / goodsId / image / name / price / wishNum / nowNum`。
struct WishItem: Equatable {
    let id: String
    let goodsId: String
    let image: String?
    let name: String
    let price: Double
    let wishNum: Int
    let nowNum: Int

    init(_ raw: JSONObject) {
        id = raw.string("id") ?? ""
        goodsId = raw.string("goodsId", "goods_id") ?? ""
        image = raw.string("image", "imageUrl", "icon")
        name = raw.string("name", "goodsName") ?? "心愿礼物"
        price = raw.double("price") ?? 0
        wishNum = raw.int("wishNum", "wish_num") ?? 0
        nowNum = raw.int("nowNum", "now_num") ?? 0
    }

    init(id: String,
         goodsId: String,
         image: String?,
         name: String,
         price: Double,
         wishNum: Int,
         nowNum: Int = 0) {
        self.id = id
        self.goodsId = goodsId
        self.image = image
        self.name = name
        self.price = price
        self.wishNum = wishNum
        self.nowNum = nowNum
    }

    /// 已收到 / 目标 (避免 nowNum > wishNum 时进度溢出)。
    var progress: Double {
        guard wishNum > 0 else { return 0 }
        return min(1, max(0, Double(nowNum) / Double(wishNum)))
    }

    var remaining: Int {
        max(0, wishNum - nowNum)
    }

    var isCompleted: Bool {
        wishNum > 0 && nowNum >= wishNum
    }

    var progressText: String {
        "已收到 \(min(nowNum, max(wishNum, nowNum)))/\(wishNum)"
    }

    var priceText: String {
        "\(String(format: "%.0f", price)) 星币"
    }

    /// 全部完成所需价值(安卓心愿单页按 数量 × 单价 汇总)。
    var totalValue: Double {
        price * Double(wishNum)
    }
}

enum WishlistError: LocalizedError, Equatable {
    case notLoggedIn
    case invalidRoom
    case invalidGift
    case invalidCount
    case countTooLarge
    case permissionDenied

    var errorDescription: String? {
        switch self {
        case .notLoggedIn: return "请先登录"
        case .invalidRoom: return "房间信息无效"
        case .invalidGift: return "请选择心愿礼物"
        case .invalidCount: return "请输入正确的心愿数量"
        case .countTooLarge: return "心愿数量不能超过 10000"
        case .permissionDenied: return "只有主播可以管理心愿单"
        }
    }
}

/// 心愿单数量校验,与安卓 `AddWishPop` 一致:1~10000,默认档位 10 / 50 / 100。
enum WishlistValidator {

    static let presets = [10, 50, 100]
    static let maximumCount = 10000

    static func validateCount(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Int(trimmed), value > 0, value <= maximumCount else { return nil }
        return value
    }

    static func validate(count: Int) -> WishlistError? {
        guard count > 0 else { return .invalidCount }
        guard count <= maximumCount else { return .countTooLarge }
        return nil
    }
}
