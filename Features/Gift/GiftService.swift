import Foundation

/// 礼物相关接口。
///
/// 参数签名**逐条对齐** Android `RoomSendGiftPresenter`(lib-ui/room-lib):
/// - 分类:`goods/goodsTab/tabList`
/// - 列表:`goods/goods/giftList`  → `pageNum` / `pageSize` / `tabId`
/// - 送礼:`goods/goods/giveGift`  → `goodsId` / `goodsNum` / `othUserIds` / `directId`
/// - 背包:`goods/goods/giveKnapsackGift` → 同上
/// - 背包列表:`user/userKnapsack/myGiftKnapsack` → `pageNum` / `pageSize`
enum GiftService {

    // 注:礼物分类接口不存在(见 `Docs/api-param-audit.md`),
    // 所以这里没有 `fetchTabs()` —— 原来那个方法返回空数组、无人调用,已删除。
    // 礼物面板现在是单列表,不假装有分类。

    // MARK: - 列表

    /// 房间礼物列表。
    ///
    /// 后端签名 `giftList(giftType)` —— 只按 `giftType` 过滤,**没有分页参数**。
    /// 原来传 `pageNum`/`pageSize`/`tabId` 是错误的,会导致礼物面板拉不到数据。
    static func fetchGifts(giftType: Int? = nil) async throws -> [GiftItem] {
        var params: [String: String] = [:]
        if let giftType {
            params["giftType"] = String(giftType)
        }

        let raw = try await APIClient.shared.request(
            Endpoint(path: API.Gift.list, method: .get, parameters: params),
            as: GiftListPayload.self
        )
        return raw.items
    }

    /// 背包礼物。`myKnapsackGiftList` 无参数。
    static func fetchBag() async throws -> [GiftItem] {
        let raw = try await APIClient.shared.request(
            Endpoint(path: API.Gift.knapsack, method: .get),
            as: GiftListPayload.self
        )
        return raw.items.map { item in
            var dict = item.raw.raw
            dict["isKnapsack"] = true
            return GiftItem(JSONObject(dict))
        }
    }

    // MARK: - 送礼

    /// 发送礼物。
    ///
    /// - Parameters:
    ///   - gift: 礼物
    ///   - recipientId: 接收人(主播或麦上用户)。与 Android `othUserIds` 对应
    ///   - count: 数量。**一次请求发 N 个**,不是发 N 次请求
    ///   - roomId: 房间 ID(`directId`)
    ///   - mode: 普通送礼 / 背包送礼
    static func send(gift: GiftItem,
                     recipientId: String,
                     count: Int,
                     roomId: String,
                     mode: GiftSendMode = .quantity) async throws -> GiftSendResult {

        guard count >= 1 else {
            throw APIError.business(code: -1, message: "礼物数量至少为 1")
        }

        // 两个接口参数不同:
        // - `giveGift(othUserIds, goodsNum, goodsId, directId, pkId)`
        // - `giveKnapsackGift(othUserIds, goodsNum, knapsackId, directId, pkId)`
        let path = (mode == .bag) ? API.Gift.sendKnapsack : API.Gift.send
        let idKey = (mode == .bag) ? "knapsackId" : "goodsId"
        let idValue = (mode == .bag) ? gift.knapsackId : gift.id

        var params: [String: String] = [
            "othUserIds": recipientId,
            "goodsNum": "\(count)",
            idKey: idValue
        ]
        if !roomId.isEmpty { params["directId"] = roomId }
        let endpoint = Endpoint(path: path, parameters: params)

        try await APIClient.shared.requestVoid(endpoint)

        let result = GiftSendResult(
            giftId: gift.id,
            giftName: gift.name,
            count: count,
            totalValue: gift.price * Double(count)
        )
        Log.net("送礼成功 \(gift.name) ×\(count) → \(recipientId)")
        return result
    }

    // MARK: - 播报

    /// 送礼后通过 IM 广播,让房间内所有人看到飘屏/连击。
    /// 对应 Android 的 `send_gift` / `send_gift_svga` 两个 cmd。
    static func broadcast(gift: GiftItem,
                          recipientId: String,
                          count: Int,
                          roomId: String) {
        var payload: [String: Any] = [
            "goodsId": gift.id,
            "goodsName": gift.name,
            "goodsNum": count,
            "othUserIds": recipientId,
            "directId": roomId
        ]
        if let icon = gift.iconURL { payload["image"] = icon }
        if let animation = gift.animationURL { payload["imageEffects"] = animation }

        let cmd = (gift.animationURL?.isEmpty == false)
            ? IMService.Cmd.sendGiftSVGA.rawValue
            : IMService.Cmd.sendGift.rawValue

        IMService.shared.sendRoomMessage(roomId: roomId, cmd: cmd, payload: payload)
    }
}

// MARK: - 响应包装

/// `goods/goods/giftList` 与 `myGiftKnapsack` 的返回。
struct GiftListPayload: Decodable {

    let raw: JSONObject

    init(from decoder: Decoder) throws {
        raw = try JSONObject(from: decoder)
    }

    var items: [GiftItem] {
        listObjects.map(GiftItem.init)
    }

    private var listObjects: [JSONObject] {
        if let rows = raw.array("rows", "list", "records", "giftList") {
            return rows
        }
        // 少数接口直接把数组放在 data 里
        if let nested = raw.object("data"), let rows = nested.array("rows", "list") {
            return rows
        }
        return []
    }
}

/// 分类接口的返回。
///
/// 这个接口的 `data` 可能是**数组**也可能是**对象包数组**,
/// 而 `JSONObject` 只能接对象,所以这里两种都试。
struct JSONArrayPayload: Decodable {

    let items: [JSONObject]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        // 形态 A: data 直接是数组
        if let array = try? container.decode([JSONObject].self) {
            items = array
            return
        }

        // 形态 B: data 是对象,数组在某个字段里
        if let object = try? container.decode(JSONObject.self) {
            // 实测:榜单接口把数组放在 `data.rankList`(上期榜是 `lastRankList`)
            if let rows = object.array("rows", "list", "rankList", "tabList", "typeList") {
                items = rows
                return
            }
            if let nested = object.object("data"),
               let rows = nested.array("rows", "list", "rankList", "tabList", "typeList") {
                items = rows
                return
            }
        }

        items = []
    }
}
