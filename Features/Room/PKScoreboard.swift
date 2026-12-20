import Foundation

/// PK 计分板。
///
/// 对应 Android `PKVideoLayout` + `PkProgressView` + 后端表
/// `zb_direct_pk_record` / `zb_direct_pk_user`。
///
/// 做成纯值类型的目的:PK 的「进度条比例」「倒计时」「胜负判定」
/// 是纯计算,不该埋在 842 行的 `PKVideoLayout` 里。抽出来就能测,
/// 也方便两个喊麦的值实时用 IM `sync_pk_data` 刷新而不动 UI。
struct PKScoreboard: Equatable {

    /// 一方(主播)
    struct Side: Equatable {
        let userId: String
        let nickname: String
        let avatar: String?
        /// 累计分值(礼物换算)
        var score: Double
    }

    var left: Side
    var right: Side
    /// PK 结束时间
    var endsAt: Date?
    /// 是否处于惩罚阶段(Android `in_penalty_start` / `in_penalty_stop`)
    var isPenaltyPhase: Bool
    /// 惩罚原因
    var penaltyReason: String?

    // MARK: - 计算

    /// 左侧占比。双方都为 0 时返回 0.5,避免进度条卡在 0 看起来像坏了。
    var leftRatio: Double {
        let total = left.score + right.score
        guard total > 0 else { return 0.5 }
        return left.score / total
    }

    var rightRatio: Double { 1 - leftRatio }

    /// 领先方。平分返回 nil。
    var leadingSide: Side? {
        if left.score > right.score { return left }
        if right.score > left.score { return right }
        return nil
    }

    /// 领先分值差
    var scoreGap: Double { abs(left.score - right.score) }

    /// 剩余秒数
    var remainingSeconds: Int {
        guard let endsAt else { return 0 }
        return max(0, Int(endsAt.timeIntervalSinceNow.rounded(.up)))
    }

    var isActive: Bool {
        guard let endsAt else { return false }
        return endsAt > Date()
    }

    /// 倒计时展示 `mm:ss`
    var countdownText: String {
        let seconds = remainingSeconds
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    // MARK: - 更新

    /// 用服务端推送的 `sync_pk_data` 更新。
    ///
    /// 只更新分值,**不动**本地的时间与阶段 ——
    /// 时间以本地时钟为准更稳(服务端推的 ts 有网络延迟,倒计时会跳)。
    mutating func applyScores(left: Double?, right: Double?) {
        if let left { self.left.score = left }
        if let right { self.right.score = right }
    }

    /// 从后端 PK 记录构造。
    static func make(from raw: JSONObject) -> PKScoreboard? {
        guard let leftUser = raw.string("userId", "leftUserId"),
              let rightUser = raw.string("toUserId", "rightUserId", "pkUserId") else {
            return nil
        }

        let leftScore = raw.double("pkNum", "userIdNum", "leftNum", "goldNum") ?? 0
        let rightScore = raw.double("toUserNum", "pkUserNum", "rightNum") ?? 0

        // 服务端一般给 `pkStatus` / `endTime`;结束时间缺失时按 5 分钟兜底
        var endsAt: Date?
        if let end = raw.string("endTime", "finishTime"), let parsed = Self.parseDate(end) {
            endsAt = parsed
        } else if raw.int("pkStatus") == 1 {
            endsAt = Date().addingTimeInterval(300)
        }

        return PKScoreboard(
            left: Side(userId: leftUser,
                       nickname: raw.string("nickname", "userName") ?? "主播A",
                       avatar: raw.string("userImage", "avatar"),
                       score: leftScore),
            right: Side(userId: rightUser,
                        nickname: raw.string("toNickname", "pkUserName") ?? "主播B",
                        avatar: raw.string("toUserImage", "pkUserImage"),
                        score: rightScore),
            endsAt: endsAt,
            isPenaltyPhase: raw.int("penaltyStatus", "isPenalty") == 1,
            penaltyReason: raw.string("pkCauseName", "penaltyReason")
        )
    }

    private static func parseDate(_ string: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.date(from: string)
    }
}
