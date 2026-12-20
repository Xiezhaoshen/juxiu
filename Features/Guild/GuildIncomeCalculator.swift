import Foundation

/// 收入分成计算。
///
/// **这是全项目里唯一直接决定「谁拿到多少钱」的客户端代码**,所以单独成文件并配满测试。
///
/// 规则来自后端 `DiamondBillServiceImpl`(一次送礼最多写 3 条钻石流水)
/// 与 `zb_config` 的 `incomeRatio` 分组:
///
/// | 角色 | 无公会 | 有公会 |
/// |---|---|---|
/// | 主播 | `userRatio` | `unionUserRatio` |
/// | 房主 | — | `unionScriptRatio` |
/// | 会长 | — | `unionTwoRatio`(只记流水,不进余额) |
/// | 公会 | — | `union.income_ratio` |
///
/// 比例单位是**百分数**(60 表示 60%),与 `zb_union.income_ratio` 一致。
struct IncomeRatios: Equatable {

    /// 无公会时主播拿的比例
    let user: Double
    /// 有公会时主播拿的比例
    let unionUser: Double
    /// 房主(房间所有者)拿的比例
    let unionScript: Double
    /// 会长拿的比例
    let unionTwo: Double

    /// 兜底值。**服务端配置缺失时用这组** —— 宁可少算,不能多算。
    static let fallback = IncomeRatios(user: 50, unionUser: 40, unionScript: 10, unionTwo: 5)

    /// 从 `zb_config` 的键值对构造。键名与后端一致。
    static func parse(_ raw: JSONObject) -> IncomeRatios {
        func value(_ keys: String..., fallback: Double) -> Double {
            for key in keys {
                if let parsed = raw.double(key) { return parsed }
            }
            return fallback
        }

        return IncomeRatios(
            user: value("userRatio", fallback: Self.fallback.user),
            unionUser: value("unionUserRatio", fallback: Self.fallback.unionUser),
            unionScript: value("unionScriptRatio", fallback: Self.fallback.unionScript),
            unionTwo: value("unionTwoRatio", fallback: Self.fallback.unionTwo)
        )
    }
}

/// 一次送礼的分成结果。
struct IncomeSplit: Equatable {

    /// 主播所得
    let anchor: Double
    /// 房主所得
    let host: Double
    /// 会长所得(只记流水)
    let president: Double
    /// 公会所得
    let guild: Double

    /// 各份额之和。正常应等于原始金额,配置异常时会小于金额(被截断)。
    var total: Double {
        round2(anchor + host + president + guild)
    }

    /// 是否因为配置超额而被截断
    func isTruncated(comparedTo amount: Double) -> Bool {
        total < round2(amount) - 0.005
    }

    private func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}

/// 分成计算器。
enum GuildIncomeCalculator {

    /// 计算一次送礼的分成。
    ///
    /// - Parameters:
    ///   - amount: 礼物价值(虚拟币)
    ///   - hasGuild: 主播是否已加入公会
    ///   - ratios: 分成比例
    ///   - guildRatio: 公会抽成比例(`zb_union.income_ratio`),仅在有公会时生效
    ///   - isRoomOwnerAnchor: 主播本人是否就是房主
    ///     (是的话主播与房主是同一人,两份合并发放,避免出现「自己给自己转一次」的流水)
    static func split(amount: Double,
                      hasGuild: Bool,
                      ratios: IncomeRatios,
                      guildRatio: Double = 0,
                      isRoomOwnerAnchor: Bool = false) -> IncomeSplit {

        guard amount > 0 else {
            return IncomeSplit(anchor: 0, host: 0, president: 0, guild: 0)
        }

        // 无公会:主播拿全部比例,其余为 0
        if !hasGuild {
            let anchor = amount * clampPercent(ratios.user) / 100
            return IncomeSplit(anchor: round2(anchor), host: 0, president: 0, guild: 0)
        }

        let anchorBase = amount * clampPercent(ratios.unionUser) / 100
        let hostBase = amount * clampPercent(ratios.unionScript) / 100
        let presidentBase = amount * clampPercent(ratios.unionTwo) / 100
        let guildBase = amount * clampPercent(guildRatio) / 100

        // 主播就是房主时合并两份
        if isRoomOwnerAnchor {
            return IncomeSplit(
                anchor: round2(anchorBase + hostBase),
                host: 0,
                president: round2(presidentBase),
                guild: round2(guildBase)
            )
        }

        return IncomeSplit(
            anchor: round2(anchorBase),
            host: round2(hostBase),
            president: round2(presidentBase),
            guild: round2(guildBase)
        )
    }

    /// 校验比例配置是否合法。
    ///
    /// 后台运营可以把 `incomeRatio` 改错(比如把四个比例都填成 80),
    /// 那样一次送礼会写出超过礼物价值的账 —— 属于资损事故。
    /// 客户端拿到的比例用于**展示预估**,所以这里必须做一次合理性检查。
    static func validate(ratios: IncomeRatios, guildRatio: Double) -> ValidationResult {
        let unionTotal = ratios.unionUser + ratios.unionScript + ratios.unionTwo + guildRatio
        let noGuildTotal = ratios.user

        var problems: [String] = []

        if ratios.user > 100 || ratios.user <= 0 {
            problems.append("主播无公会比例应在 0~100 之间")
        }
        if unionTotal > 100.001 {
            problems.append(String(format: "有公会时各比例合计 %.1f%%,超过 100%%", unionTotal))
        }
        if ratios.unionUser <= 0 {
            problems.append("主播有公会比例必须大于 0")
        }
        if guildRatio < 0 {
            problems.append("公会抽成不能为负")
        }

        return ValidationResult(
            isValid: problems.isEmpty,
            noGuildTotal: noGuildTotal,
            unionTotal: unionTotal,
            problems: problems
        )
    }

    struct ValidationResult {
        let isValid: Bool
        let noGuildTotal: Double
        let unionTotal: Double
        let problems: [String]
    }

    // MARK: - 工具

    /// 把比例限制在 0~100,防止负数或超范围导致金额算出诡异结果
    private static func clampPercent(_ value: Double) -> Double {
        min(max(value, 0), 100)
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}
