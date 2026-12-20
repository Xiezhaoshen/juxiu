import Foundation

/// 等级档位。
///
/// 对应后端表 `zb_level_wealth` / `zb_level_charm`:
/// `level`(1 主档 / 2 细分档)、`name`、`icon`、`integral_num`(门槛值)。
///
/// 那张表把「主档」和「细分档」混在一起用 `level` 字段区分,
/// 客户端只关心门槛与名字,所以这里统一成一个有序数组。
struct LevelTier {

    let raw: JSONObject

    init(_ raw: JSONObject) { self.raw = raw }

    /// 等级序号。后端 `level` 为 1 或 2 时表示主档/细分档,
    /// 真正用于展示的序号在 `grade` / `sort` 里,取不到就退回 `level`。
    var level: Int {
        raw.int("grade", "sort", "levelNo", "level") ?? 0
    }

    var name: String {
        raw.string("name", "levelName", "title") ?? "Lv.\(level)"
    }

    var icon: String? { raw.string("icon", "image", "iconUrl") }

    /// 升级门槛(财富值 / 魅力值)
    var threshold: Double {
        raw.double("integralNum", "integral_num", "needNum", "threshold") ?? 0
    }
}

/// 等级进度。
///
/// 纯计算,不依赖网络与 UI。做成值类型是为了能测 ——
/// 「还差多少升级」算错会让用户觉得平台在黑他的数据。
struct LevelProgress {

    /// 按门槛升序排列的档位
    let tiers: [LevelTier]
    /// 当前值(财富值 / 魅力值)
    let currentValue: Double

    init(tiers: [LevelTier], currentValue: Double) {
        // 后端返回顺序不保证,这里按门槛排序并去掉重复门槛 ——
        // 不排序的话「当前等级」会算出一个随机结果。
        let sorted = tiers
            .filter { $0.threshold >= 0 }
            .sorted { $0.threshold < $1.threshold }

        var deduped: [LevelTier] = []
        for tier in sorted {
            if let last = deduped.last, last.threshold == tier.threshold {
                continue
            }
            deduped.append(tier)
        }

        self.tiers = deduped
        self.currentValue = max(0, currentValue)
    }

    /// 当前所在档位。低于最低门槛时返回第一档(而不是 nil)——
    /// 新用户也应该看到「Lv.1」,而不是空白。
    var currentTier: LevelTier? {
        guard !tiers.isEmpty else { return nil }
        // 找到最后一个门槛 <= 当前值 的档位
        return tiers.last { $0.threshold <= currentValue } ?? tiers.first
    }

    /// 下一档位。已是最高档时返回 nil。
    var nextTier: LevelTier? {
        guard let current = currentTier,
              let index = tiers.firstIndex(where: { $0.threshold == current.threshold }) else {
            return nil
        }
        let next = index + 1
        return tiers.indices.contains(next) ? tiers[next] : nil
    }

    /// 当前段内的进度 0~1。
    ///
    /// - 已满级:1
    /// - 没有下一档:1
    /// - 低于首档门槛:按首档门槛算比例(不会出现负数)
    var progressRatio: Double {
        guard let current = currentTier else { return 0 }
        guard let next = nextTier else { return 1 }

        let span = next.threshold - current.threshold
        guard span > 0 else { return 1 }

        let progressed = currentValue - current.threshold
        return min(max(progressed / span, 0), 1)
    }

    /// 距离下一档还差多少。已满级返回 0。
    var remaining: Double {
        guard let next = nextTier else { return 0 }
        return max(0, next.threshold - currentValue)
    }

    /// 是否已满级
    var isMaxLevel: Bool { nextTier == nil && !tiers.isEmpty }

    var progressText: String {
        if tiers.isEmpty { return "" }
        if isMaxLevel { return "已达最高等级" }
        return "还差 \(Self.format(remaining)) 升级"
    }

    /// 门槛值格式化:整数不带小数,超万用万
    static func format(_ value: Double) -> String {
        if value >= 10_000 {
            let wan = value / 10_000
            if wan == wan.rounded() { return "\(Int(wan))万" }
            return String(format: "%.1f万", wan)
        }
        if value == value.rounded() { return "\(Int(value))" }
        return String(format: "%.1f", value)
    }
}

/// 等级服务。
enum LevelService {

    enum Kind {
        case wealth
        case charm

        var myPath: String {
            switch self {
            case .wealth: return API.Level.myWealth
            case .charm: return API.Level.myCharm
            }
        }

        var title: String {
            switch self {
            case .wealth: return "财富等级"
            case .charm: return "魅力等级"
            }
        }
    }

    /// 拉当前用户的等级值。
    ///
    /// ⚠️ 后端**只提供「我的等级」,没有等级全表接口**。
    /// 所以这里返回的 `tiers` 是空的 —— 页面只能显示当前等级,
    /// 画不出完整档位表与进度百分比。
    ///
    /// 要恢复进度条,需要后端补一个等级全表接口,或把档位配置塞进
    /// `config/queryConfig` 下发。在那之前不做假数据填充 ——
    /// 编一份档位表出来比显示不全更糟。
    static func fetchProgress(kind: Kind) async throws -> LevelProgress {
        let mine = try await APIClient.shared.requestOptional(
            Endpoint(path: kind.myPath),
            as: JSONObject.self
        )

        let value = mine?.double("integralNum", "charmNum", "wealthNum", "num", "levelNum") ?? 0
        return LevelProgress(tiers: [], currentValue: value)
    }
}
