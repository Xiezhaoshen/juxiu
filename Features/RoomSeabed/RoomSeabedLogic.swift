import Foundation

// MARK: - 轮次

enum SeabedRoundPhase: Equatable {
    case idle
    case betting
    case exploring
}

enum SeabedRoundTick: Equatable {
    case idle
    case ticking
    case enteredExploring
    case exploreFinished
}

/// 本地轮次时钟。后端 `countdownTime` 是整轮剩余秒数（60 → 0），
/// 只在进入页面/切轮时用来对齐；下注 50 秒、探险 10 秒由客户端推进，
/// 与 Android `OceanGamePop` 的 `BET_SECONDS = 50` / `EXPLORE_SECONDS = 10` 一致。
struct SeabedRoundClock {

    static let betSeconds = 50
    static let exploreSeconds = 10

    private(set) var phase: SeabedRoundPhase = .idle
    private(set) var remaining = 0

    var canSubmit: Bool { phase == .betting }

    /// 进入页面时根据 `gameStatus.countdownTime` 对齐阶段。
    /// - 剩余 > 10s：下注段，取 `countdown - 10`（最多 50s）
    /// - 剩余 1...10s：探险段
    /// - 剩余 <= 0：服务端可能尚未切轮，返回 nil 交给页面重试
    static func initial(countdown: Int) -> (phase: SeabedRoundPhase, seconds: Int)? {
        guard countdown > 0 else { return nil }
        if countdown > exploreSeconds {
            return (.betting, min(countdown - exploreSeconds, betSeconds))
        }
        return (.exploring, min(countdown, exploreSeconds))
    }

    mutating func enterBetting(seconds: Int) {
        phase = .betting
        remaining = max(1, min(seconds, Self.betSeconds))
    }

    mutating func enterExploring(seconds: Int) {
        phase = .exploring
        remaining = max(1, min(seconds, Self.exploreSeconds))
    }

    mutating func reset() {
        phase = .idle
        remaining = 0
    }

    /// 每秒推进。下注段走完会自动转入 10 秒探险段。
    @discardableResult
    mutating func tick() -> SeabedRoundTick {
        switch phase {
        case .idle:
            return .idle

        case .betting:
            remaining -= 1
            if remaining <= 0 {
                phase = .exploring
                remaining = Self.exploreSeconds
                return .enteredExploring
            }
            return .ticking

        case .exploring:
            remaining -= 1
            if remaining <= 0 {
                phase = .idle
                remaining = 0
                return .exploreFinished
            }
            return .ticking
        }
    }

    var countdownText: String {
        switch phase {
        case .idle:
            return "等待下一轮"
        case .betting:
            return "下注倒计时 \(SeabedFormatter.mmss(remaining))"
        case .exploring:
            return "探险中 \(remaining)"
        }
    }
}

// MARK: - 下注草稿

/// 本地待提交下注。每次提交后由页面清空；服务端返回的累计下注另行保存。
struct SeabedBetDraft {

    /// 后端 `GameSeabedBetServiceImpl.MAX_BET_DEW_NUM`。
    static let maxPerSpecies = 2000

    private(set) var amounts: [String: Int] = [:]

    var total: Int {
        amounts.values.reduce(0, +)
    }

    func amount(for seabedId: String) -> Int {
        amounts[SeabedID.normalize(seabedId)] ?? 0
    }

    mutating func add(seabedId: String, step: Int) {
        let key = SeabedID.normalize(seabedId)
        guard !key.isEmpty, step > 0 else { return }
        let current = amounts[key] ?? 0
        amounts[key] = min(Self.maxPerSpecies, current + step)
    }

    mutating func subtract(seabedId: String, step: Int) {
        let key = SeabedID.normalize(seabedId)
        guard !key.isEmpty, step > 0 else { return }
        let next = max(0, (amounts[key] ?? 0) - step)
        if next == 0 {
            amounts.removeValue(forKey: key)
        } else {
            amounts[key] = next
        }
    }

    mutating func clear() {
        amounts.removeAll()
    }

    /// 按页面展示顺序生成 `batchBet` 的 `betList`。
    func items(orderedIds: [String]) -> [SeabedBetItem] {
        var seen = Set<String>()
        var result: [SeabedBetItem] = []

        for rawId in orderedIds {
            let id = SeabedID.normalize(rawId)
            guard !id.isEmpty, seen.insert(id).inserted else { continue }
            guard let dew = amounts[id], dew > 0 else { continue }
            result.append(SeabedBetItem(seabedId: id, dewNum: dew))
        }
        return result
    }
}

enum SeabedBetValidation: Equatable {
    case empty
    case unavailable
    case exceedsBalance(available: Int)
    case ok
}

enum SeabedBetValidator {

    /// 下注前校验：先看是否有输入，再看阶段/后端开关，最后做本地露珠余额门闩。
    static func validate(draft: SeabedBetDraft,
                         phase: SeabedRoundPhase,
                         canBet: Bool,
                         isGameOpen: Bool,
                         availableDew: Int?) -> SeabedBetValidation {
        if draft.total <= 0 {
            return .empty
        }
        if phase != .betting || !canBet || !isGameOpen {
            return .unavailable
        }
        if let availableDew, draft.total > max(0, availableDew) {
            return .exceedsBalance(available: max(0, availableDew))
        }
        return .ok
    }
}

// MARK: - 开奖计算

/// 本轮开奖结果快照。`ownBetDewNum` 是自己在开奖生物上的累计下注。
struct SeabedRewardSummary {

    let winnerId: String
    let winnerName: String
    let winnerImageURL: String?
    let multiple: Int
    let ownBetDewNum: Int
    let dewdropToDiamond: Int

    var isWinner: Bool { ownBetDewNum > 0 }

    /// 与后端一致：下注露珠 × 倍数 × 露珠→星币汇率。
    var winIntegralNum: Int64 {
        SeabedRewardCalculator.winIntegral(dewNum: ownBetDewNum,
                                           multiple: multiple,
                                           rate: dewdropToDiamond)
    }
}

enum SeabedRewardCalculator {

    static func winIntegral(dewNum: Int, multiple: Int, rate: Int) -> Int64 {
        Int64(max(0, dewNum)) * Int64(max(0, multiple)) * Int64(max(0, rate))
    }
}

// MARK: - 兑换

enum SeabedExchangeValidator {

    /// Android `OceanExchangePop` 的自定义数量上限为 10000。
    static let maxQuantity = 10000

    static func parseQuantity(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let value = Int(trimmed) else { return nil }
        guard value >= 1, value <= maxQuantity else { return nil }
        return value
    }

    static func totalPrice(unitPrice: Double, quantity: Int) -> Double {
        guard unitPrice > 0, quantity > 0 else { return 0 }
        return unitPrice * Double(quantity)
    }
}

// MARK: - 文案 / 格式化

enum SeabedFormatter {

    static func mmss(_ seconds: Int) -> String {
        let value = max(0, seconds)
        return String(format: "%02d:%02d", value / 60, value % 60)
    }

    static func amount(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    static func announcementText(_ item: SeabedWinAnnouncement) -> String {
        let nickname = item.nickname.isEmpty ? "用户" : item.nickname
        let goods = item.goodsName ?? "礼物"
        return "\(nickname) 获得 \(goods) ×\(max(1, item.goodsNum))"
    }

    /// 后端 `isWin`：0 无、1 抽中、2 未抽中、3 等待揭晓。
    static func consumeStatusText(_ value: Int) -> String {
        switch value {
        case 1: return "中奖"
        case 2: return "未中奖"
        case 3: return "等待揭晓"
        default: return "未参与"
        }
    }
}
