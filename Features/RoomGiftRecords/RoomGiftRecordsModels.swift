import Foundation

/// 直播间送礼记录。后端 `DirectDiamondBillVo`(继承 `DiamondBill`):
/// `sendUserName / sendUserAvatar / userName / userAvatar / giftImage /
/// giftName / giftNum / integralNum / showTime`。
struct RoomGiftRecord: Equatable {
    let id: String
    let senderId: String
    let senderName: String
    let senderAvatar: String?
    let receiverName: String
    let receiverAvatar: String?
    let giftName: String
    let giftImage: String?
    let giftNum: Int
    let amount: Double
    let showTime: String

    init(_ raw: JSONObject) {
        id = raw.string("id") ?? ""
        senderId = raw.string("fromUserId", "sendUserId", "userId") ?? ""
        senderName = raw.string("sendUserName", "fromUserName") ?? "用户"
        senderAvatar = raw.string("sendUserAvatar", "fromUserAvatar", "avatar")
        receiverName = raw.string("userName", "nickname", "toUserName") ?? "主播"
        receiverAvatar = raw.string("userAvatar")
        giftName = raw.string("giftName", "goodsName") ?? "礼物"
        giftImage = raw.string("giftImage", "image")
        giftNum = raw.int("giftNum", "goodsNum", "num") ?? 1
        amount = raw.double("integralNum", "diamondNum", "price") ?? 0
        showTime = raw.string("showTime", "createTime") ?? ""
    }

    var title: String {
        "\(senderName) 送给 \(receiverName)"
    }

    var giftText: String {
        "\(giftName) × \(giftNum)"
    }

    var amountText: String {
        "\(String(format: "%.0f", amount)) 星钻"
    }
}
