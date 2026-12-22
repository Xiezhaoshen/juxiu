import Foundation

/// 海洋生物编号归一化。
///
/// 后端 `seabedId` 在 HTTP 与 IM 两条链路里有时是字符串、有时会被
/// JSON 数字化成 `"123.0"`。比较前统一去掉首尾空白、`"null"` 和 `.0`。
enum SeabedID {

    static func normalize(_ raw: String?) -> String {
        guard let raw else { return "" }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.lowercased() != "null" else { return "" }

        if trimmed.hasSuffix(".0") {
            let prefix = trimmed.dropLast(2)
            if !prefix.isEmpty, prefix.allSatisfy({ $0.isNumber }) {
                return String(prefix)
            }
        }
        return trimmed
    }
}

/// `getGameConfig` 返回的海洋生物。对应 `GameSeabedConfigVO.SeabedInfo`。
struct SeabedSpecies {

    let id: String
    let name: String
    let imageURL: String?
    let sort: Int
    let multiple: Int
    let bl: Double
    let userBetDewNum: Int

    init(_ raw: JSONObject) {
        self.id = SeabedID.normalize(raw.string("id"))
        self.name = raw.string("name") ?? "海洋生物"
        self.imageURL = raw.string("image")
        self.sort = raw.int("sort") ?? 0
        self.multiple = max(1, raw.int("multiple") ?? 1)
        self.bl = raw.double("bl") ?? 0
        self.userBetDewNum = max(0, raw.int("userBetDewNum") ?? 0)
    }
}

/// `getGameConfig` 返回。露珠余额 + 海洋生物列表。
struct SeabedGameConfig {

    let oceanDewNum: Int
    let species: [SeabedSpecies]

    init(_ raw: JSONObject) {
        self.oceanDewNum = max(0, raw.int("oceanDewNum") ?? 0)
        self.species = (raw.array("seabedList") ?? [])
            .map(SeabedSpecies.init)
            .filter { !$0.id.isEmpty }
    }
}

/// `gameStatus` 返回。对应 `GameSeabedStatusVO`。
struct SeabedStatus {

    let isOpen: Int
    let canBet: Int
    let countdownTime: Int
    let seabedId: String?
    let seabedName: String?
    let seabedImage: String?

    init(_ raw: JSONObject) {
        self.isOpen = raw.int("isOpen") ?? 0
        self.canBet = raw.int("canBet") ?? 0
        self.countdownTime = max(0, raw.int("countdownTime") ?? 0)

        let winnerId = SeabedID.normalize(raw.string("seabedId"))
        self.seabedId = winnerId.isEmpty ? nil : winnerId
        self.seabedName = raw.string("seabedName")
        self.seabedImage = raw.string("seabedImage")
    }

    var isGameOpen: Bool { isOpen == 1 }
    var allowsBet: Bool { isGameOpen && canBet == 1 }
}

/// 批量下注的单条请求。
struct SeabedBetItem: Equatable {
    let seabedId: String
    let dewNum: Int
}

/// `batchBet` 响应里的下注记录。`dewNum` 是该生物在本轮的**累计**下注，
/// 因为后端 `userBatchBetTwo` 是追加模式。
struct SeabedBetRecord {

    let id: String
    let seabedId: String
    let seabedName: String
    let dewNum: Int

    init(_ raw: JSONObject) {
        self.id = raw.string("id") ?? ""
        self.seabedId = SeabedID.normalize(raw.string("seabedId"))
        self.seabedName = raw.string("seabedName") ?? ""
        self.dewNum = max(0, raw.int("dewNum") ?? 0)
    }
}

/// `batchBet` 响应。对应 `GameSeabedBatchBetResponseVO`。
struct SeabedBatchBetResult {

    let success: Bool
    let message: String
    let remainingDewNum: Int?
    let betRecordList: [SeabedBetRecord]

    init(_ raw: JSONObject) {
        self.success = raw.bool("success") ?? false
        self.message = raw.string("message") ?? ""
        self.remainingDewNum = raw.int("remainingDewNum")
        self.betRecordList = (raw.array("betRecordList") ?? []).map(SeabedBetRecord.init)
    }
}

/// `winAnnouncement` 返回。对应 `GameSeabedWinAnnouncementVO`。
struct SeabedWinAnnouncement {

    let id: String
    let userId: String?
    let nickname: String
    let winIntegralNum: Int
    let winTime: String?
    let goodsId: String?
    let goodsName: String?
    let goodsImage: String?
    let goodsNum: Int

    init(_ raw: JSONObject) {
        self.id = raw.string("id") ?? ""
        self.userId = raw.string("userId")
        self.nickname = raw.string("nickname") ?? "用户"
        self.winIntegralNum = max(0, raw.int("winIntegralNum") ?? 0)
        self.winTime = raw.string("winTime")
        self.goodsId = raw.string("goodsId")
        self.goodsName = raw.string("goodsName")
        self.goodsImage = raw.string("goodsImage")
        self.goodsNum = max(0, raw.int("goodsNum") ?? 0)
    }
}

/// 消费记录里的奖励商品。对应 `GameSeabedConsumeRecordVO.RewardGoodsInfo`。
struct SeabedRewardGoods {

    let goodsId: String
    let goodsName: String
    let goodsImage: String?
    let goodsPrice: Double
    let goodsNum: Int
    let totalPrice: Double

    init(_ raw: JSONObject) {
        self.goodsId = raw.string("goodsId") ?? ""
        self.goodsName = raw.string("goodsName") ?? "礼物"
        self.goodsImage = raw.string("goodsImage")
        self.goodsPrice = raw.double("goodsPrice") ?? 0
        self.goodsNum = max(0, raw.int("goodsNum") ?? 0)
        self.totalPrice = raw.double("totalPrice") ?? 0
    }
}

/// 消费记录里被下注的海洋生物。对应 `GameSeabedConsumeRecordVO.SeabedInfo`。
struct SeabedConsumeBet {

    let seabedId: String
    let seabedName: String
    let seabedImage: String?
    let dewNum: Int

    init(_ raw: JSONObject) {
        self.seabedId = SeabedID.normalize(raw.string("seabedId"))
        self.seabedName = raw.string("seabedName") ?? "海洋生物"
        self.seabedImage = raw.string("seabedImage")
        self.dewNum = max(0, raw.int("dewNum") ?? 0)
    }
}

/// `consumeRecord` 返回。对应 `GameSeabedConsumeRecordVO`。
struct SeabedConsumeRecord {

    let logId: String
    let time: String
    let lightSeabedName: String?
    let lightSeabedImage: String?
    let isWin: Int
    let dewNum: Int
    let rewardIntegralNum: Int
    let rewardGoodsList: [SeabedRewardGoods]
    let seabedList: [SeabedConsumeBet]

    init(_ raw: JSONObject) {
        self.logId = raw.string("logId") ?? ""
        self.time = raw.string("time") ?? ""
        self.lightSeabedName = raw.string("lightSeabedName")
        self.lightSeabedImage = raw.string("lightSeabedImage")
        self.isWin = raw.int("isWin") ?? 0
        self.dewNum = max(0, raw.int("dewNum") ?? 0)
        self.rewardIntegralNum = max(0, raw.int("rewardIntegralNum") ?? 0)
        self.rewardGoodsList = (raw.array("rewardGoodsList") ?? []).map(SeabedRewardGoods.init)
        self.seabedList = (raw.array("seabedList") ?? []).map(SeabedConsumeBet.init)
    }
}

/// `exploreRecord` 返回。对应 `GameSeabedExploreRecordVO`。
struct SeabedExploreRecord {

    let id: String
    let time: String
    let seabedId: String
    let seabedName: String
    let seabedImage: String?

    init(_ raw: JSONObject) {
        self.id = raw.string("id") ?? ""
        self.time = raw.string("time") ?? ""
        self.seabedId = SeabedID.normalize(raw.string("seabedId"))
        self.seabedName = raw.string("seabedName") ?? "海洋生物"
        self.seabedImage = raw.string("seabedImage")
    }
}

/// `getGoods` 返回的探险礼物（后端 `Goods`，`giftType = 6`）。
struct SeabedGoods {

    let id: String
    let name: String
    let imageURL: String?
    let price: Double

    init(_ raw: JSONObject) {
        self.id = raw.string("id") ?? ""
        self.name = raw.string("name") ?? "探险礼物"
        self.imageURL = raw.string("image")
        self.price = max(0, raw.double("price") ?? 0)
    }
}

/// `receiveDew` 返回。对应 `GameSeabedReceiveDewResponseVO`。
struct SeabedReceiveDewResponse {

    let dewNum: Int
    let giveId: String
    let availableDewNum: Int

    init(_ raw: JSONObject) {
        self.dewNum = max(0, raw.int("dewNum") ?? 0)
        self.giveId = raw.string("giveId") ?? ""
        self.availableDewNum = max(0, raw.int("availableDewNum") ?? 0)
    }
}

/// IM `sync_seabed_rewards` 信令载荷。
///
/// Android 只在 `parseGameResult` 里读取 `seabedId`、`secondNum`、
/// `dewdropToDiamond`；经核对源码，不存在 `sync_play` 等其它海底信令，
/// 所以这里只实现这一条真实存在的命令。
struct SeabedRewardSignal {

    let seabedId: String
    let secondNum: Int
    let dewdropToDiamond: Int

    /// 从 `gameStatus` 兜底构造时使用（status 只提供中奖生物，不给汇率）。
    init(seabedId: String, secondNum: Int, dewdropToDiamond: Int) {
        self.seabedId = seabedId
        self.secondNum = secondNum
        self.dewdropToDiamond = dewdropToDiamond
    }

    init?(_ raw: JSONObject) {
        let id = SeabedID.normalize(raw.string("seabedId"))
        guard !id.isEmpty else { return nil }

        self.seabedId = id
        self.secondNum = raw.int("secondNum", "second_num") ?? 0

        if let rate = raw.int("dewdropToDiamond", "dewDropToDiamond", "dewdrop_to_diamond") {
            self.dewdropToDiamond = max(0, rate)
        } else if let rate = raw.double("dewdropToDiamond", "dewDropToDiamond", "dewdrop_to_diamond") {
            self.dewdropToDiamond = max(0, Int(rate.rounded()))
        } else {
            self.dewdropToDiamond = 0
        }
    }
}
