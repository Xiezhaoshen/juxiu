import Foundation

/// 直播间红包。后端 `DirectRedEnvelope`。
struct RedPacket: Equatable {
    let id: String
    let directId: String
    let userId: String
    let quantity: Int
    let integralNum: Double
    let countDown: Int
    /// 0 拼手气红包 / 1 口令红包
    let participation: Int
    let command: String
    let nickname: String
    let avatar: String?
    let startTime: Int64
    let currentTime: Int64

    init(_ raw: JSONObject) {
        id = raw.string("id") ?? ""
        directId = raw.string("directId", "direct_id") ?? ""
        userId = raw.string("userId", "user_id") ?? ""
        quantity = raw.int("quantity") ?? 0
        integralNum = raw.double("integralNum", "integral_num") ?? 0
        countDown = raw.int("countDown", "count_down") ?? 0
        participation = raw.int("participation") ?? 0
        command = raw.string("command") ?? ""
        nickname = raw.string("nickname", "nickName") ?? "用户"
        avatar = raw.string("avatar", "image")
        // 后端给的是毫秒时间戳(Long)。JSON 里可能超过 Int32。
        startTime = Int64(raw.double("startTime", "start_time") ?? 0)
        currentTime = Int64(raw.double("currentTime", "current_time") ?? 0)
    }

    var isPasswordMode: Bool { participation == 1 }

    /// 剩余秒数。后端 `startTime` = createTime + countDown*60*1000。
    func remainingSeconds(nowMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> Int {
        guard startTime > 0 else { return 0 }
        return max(0, Int((startTime - nowMillis) / 1000))
    }

    func isExpired(nowMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> Bool {
        remainingSeconds(nowMillis: nowMillis) == 0
    }

    var methodTitle: String {
        isPasswordMode ? "口令红包" : "拼手气红包"
    }

    var countText: String {
        "\(String(format: "%.0f", integralNum)) 星币 · \(quantity) 个"
    }
}

/// 兼容后端 `data` 既可能是数字也可能是字符串的金额
/// (安卓 `getRedPacket` 的 `ICallback<String>`,后端实体是 Double)。
struct FlexibleDouble: Decodable {
    let value: Double

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            value = number
        } else if let text = try? container.decode(String.self),
                  let parsed = Double(text) {
            value = parsed
        } else {
            value = 0
        }
    }
}

/// 红包领取记录项(`RedPacketResultBean.DirectRedEnvelopeListDTO`)。
struct RedPacketDetail: Equatable {
    let nickname: String
    let avatar: String?
    let amount: Double

    init(_ raw: JSONObject) {
        nickname = raw.string("nickname", "nickName", "userName") ?? "用户"
        avatar = raw.string("avatar", "userAvatar", "image")
        amount = raw.double("integralNum", "amount", "money") ?? 0
    }
}

/// 红包领取结果。后端 `getRedPacket` 返回 `Double` 金额。
struct RedPacketGrabResult: Equatable {
    let amount: Double
}

/// 发红包表单。
struct RedPacketForm: Equatable {
    var mode: RedPacketParticipation = .lucky
    var amount: Double = 0
    var quantity: Int = 0
    var countDown: RedPacketCountdown = .fiveMinutes
    var password: String = ""

    var isValid: Bool {
        guard amount > 0, quantity > 0 else { return false }
        if mode == .password, password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return false
        }
        return true
    }
}

enum RedPacketParticipation: Int, CaseIterable {
    case lucky = 0
    case password = 1

    var title: String {
        switch self {
        case .lucky: return "拼手气红包"
        case .password: return "口令红包"
        }
    }
}

enum RedPacketCountdown: Int, CaseIterable {
    case oneMinute = 1
    case threeMinutes = 3
    case fiveMinutes = 5

    var title: String {
        "\(rawValue) 分钟"
    }
}

enum RedPacketError: LocalizedError, Equatable {
    case notLoggedIn
    case invalidRoom
    case invalidAmount
    case invalidQuantity
    case passwordRequired
    case passwordIncorrect

    var errorDescription: String? {
        switch self {
        case .notLoggedIn: return "请先登录"
        case .invalidRoom: return "房间信息无效"
        case .invalidAmount: return "请输入正确的红包金额"
        case .invalidQuantity: return "请输入正确的红包个数"
        case .passwordRequired: return "请输入红包口令"
        case .passwordIncorrect: return "口令不正确"
        }
    }
}

enum RedPacketValidator {

    static func validate(_ form: RedPacketForm) -> RedPacketError? {
        guard form.amount > 0, form.amount.isFinite else { return .invalidAmount }
        guard form.quantity > 0 else { return .invalidQuantity }
        if form.mode == .password,
           form.password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .passwordRequired
        }
        return nil
    }

    static func validatePassword(_ input: String, expected: String) -> Bool {
        let trimmedInput = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedExpected = expected.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedExpected.isEmpty else { return true }
        return trimmedInput == trimmedExpected
    }
}
