import Foundation

/// 房间能力模型。
///
/// **这是本次重写最重要的一个抽象。**
///
/// Android 端用 `roomType` 做硬分支:
/// - 取值 `1 / 2 / 3 / 4 / 7 / 8 / 99 / 100`(视频直播、语音房、多人交友、KTV、结婚房、
///   星球房、相亲厅、拍卖房),再叠加三角游戏房、海洋游戏房
/// - 为此写了 **4 套几乎重复的麦位 Adapter**:
///   `Wheat9Adapter` 804 行、`Wheat9AuctionAdapter` 608 行、
///   `Wheat9KtvDefaultAdapter` 643 行、`Wheat9DefaultAdapter` 473 行
/// - `Room9View` 里 `if (roomType == 100) {...} else if (roomType == 4) {...}`
///   这类分支重复十余处
///
/// 本模型把这些差异拆成**正交的能力开关**:
/// 房间不再是一个数字,而是一组布尔值与布局。
/// 于是「拍卖房」= 普通语音房 + `hasAuction`,
/// 「KTV 房」= 普通语音房 + `hasKtv`,
/// 视图只需要一套,行为由开关驱动。
///
/// 更重要的收益:新增房型**不用改客户端**,由服务端 `zb_config` 下发能力即可。
struct RoomAbility: Equatable {

    /// 麦位数量。0 表示没有麦位(纯视频直播)
    let seatCount: Int
    /// 主播是否有视频画面(视频直播为 true,纯语音房为 false)
    let hasVideo: Bool
    /// 观众是否可申请上麦
    let hasMicUp: Bool
    /// 是否支持跨房 PK
    let hasPk: Bool
    /// 是否支持竞拍上麦
    let hasAuction: Bool
    /// 是否支持 KTV(伴奏 + 歌词)
    let hasKtv: Bool
    /// 是否是星球房(CP / 牵手玩法)
    let hasPlanet: Bool
    /// 是否挂载小游戏(三角游戏、海洋游戏等)
    let hasGame: Bool

    /// 布局形态。视图层只按这个枚举分支,**不再看 roomType**。
    enum Layout: String {
        /// 全屏视频 + 底部连麦条(单人视频直播)
        case videoHero
        /// 视频上方 + 9 宫格麦位(视频 + 语音混合)
        case videoWithSeats
        /// 纯语音 9 宫格
        case voiceGrid
        /// 双人(1v1,相亲/连麦)
        case duo
    }

    /// 布局推导。
    ///
    /// **双人房优先判断**:相亲厅(99)与结婚房(7)虽然带视频,
    /// 但 2 个麦位的语义就是「一对一」,应当用 `.duo` 而不是 `.videoWithSeats`。
    var layout: Layout {
        if seatCount == 2 { return .duo }
        if hasVideo {
            return seatCount == 0 ? .videoHero : .videoWithSeats
        }
        return .voiceGrid
    }

    /// 便捷:是否是纯语音房(不需要渲染视频)
    var isAudioOnly: Bool { !hasVideo }
}

// MARK: - 解析

/// 把后端房间类型翻译成能力模型。
///
/// Android 端 `roomType` 的实测取值与语义(来自 `SettingMoreAdapter`、`Room9View`、
/// `Wheat9*Adapter` 的分支条件):
///
/// | roomType | 含义 | 依据 |
/// |---|---|---|
/// | 1 | 单人视频直播 | `RoomVideoView` |
/// | 2 | 语音房(1v1 PK) | `SettingMoreAdapter:123` |
/// | 3 | 多人交友房(发起 PK) | `SettingMoreAdapter:125` |
/// | 4 | KTV | `Wheat9KtvDefaultAdapter` |
/// | 7 | 结婚房 | `SettingMoreAdapter:102` |
/// | 8 | 星球房 | `PlanetRoomView` |
/// | 99 | 相亲厅 | `SettingMoreAdapter:104` |
/// | 100 | 拍卖房 | `Wheat9AuctionAdapter` |
enum RoomAbilityResolver {

    /// 后端 `direct_type_id` 的兜底:1 直播 / 2 音频 / 3 小窝 / 4 KTV / 9 星球房
    static func resolve(roomType: Int, serverOverrides: [String: Any]? = nil) -> RoomAbility {
        var ability = base(for: roomType)

        // 服务端下发的能力覆盖优先级最高。
        // 对应 `zb_config` 里的房间配置,新增玩法时不用发版。
        if let overrides = serverOverrides {
            ability = apply(overrides: overrides, to: ability)
        }

        return ability
    }

    private static func base(for roomType: Int) -> RoomAbility {
        switch roomType {
        case 1:
            // 单人视频直播:全屏画面,无麦位
            return RoomAbility(seatCount: 0, hasVideo: true, hasMicUp: false,
                               hasPk: true, hasAuction: false, hasKtv: false,
                               hasPlanet: false, hasGame: false)

        case 2:
            // 语音房:9 麦,支持 1v1 PK
            return RoomAbility(seatCount: 9, hasVideo: false, hasMicUp: true,
                               hasPk: true, hasAuction: false, hasKtv: false,
                               hasPlanet: false, hasGame: false)

        case 3:
            // 多人交友房
            return RoomAbility(seatCount: 9, hasVideo: false, hasMicUp: true,
                               hasPk: true, hasAuction: false, hasKtv: false,
                               hasPlanet: false, hasGame: true)

        case 4:
            // KTV:麦位 + 伴奏 + 歌词
            return RoomAbility(seatCount: 9, hasVideo: false, hasMicUp: true,
                               hasPk: false, hasAuction: false, hasKtv: true,
                               hasPlanet: false, hasGame: false)

        case 7:
            // 结婚房:双人 + CP 玩法
            return RoomAbility(seatCount: 2, hasVideo: true, hasMicUp: true,
                               hasPk: false, hasAuction: false, hasKtv: false,
                               hasPlanet: true, hasGame: false)

        case 8:
            // 星球房
            return RoomAbility(seatCount: 9, hasVideo: false, hasMicUp: true,
                               hasPk: false, hasAuction: false, hasKtv: false,
                               hasPlanet: true, hasGame: false)

        case 99:
            // 相亲厅:双人对话
            return RoomAbility(seatCount: 2, hasVideo: true, hasMicUp: true,
                               hasPk: false, hasAuction: false, hasKtv: false,
                               hasPlanet: false, hasGame: false)

        case 100:
            // 拍卖房:麦位 + 竞拍
            return RoomAbility(seatCount: 9, hasVideo: false, hasMicUp: true,
                               hasPk: false, hasAuction: true, hasKtv: false,
                               hasPlanet: false, hasGame: false)

        default:
            // 未知房型一律降级为纯语音房,保证不崩、可用。
            // 这一点比 Android 更稳:Android 的 if-else 链遇到未知值会落到默认分支,
            // 但 4 套 Adapter 里只有一套会被正确初始化,容易出现空视图。
            Log.warn("未知房型 \(roomType),降级为语音房")
            return RoomAbility(seatCount: 9, hasVideo: false, hasMicUp: true,
                               hasPk: false, hasAuction: false, hasKtv: false,
                               hasPlanet: false, hasGame: false)
        }
    }

    /// 服务端能力覆盖。键名与 `RoomAbility` 字段一一对应。
    private static func apply(overrides: [String: Any], to ability: RoomAbility) -> RoomAbility {
        func int(_ key: String, _ fallback: Int) -> Int {
            if let value = overrides[key] as? Int { return value }
            if let value = overrides[key] as? String, let parsed = Int(value) { return parsed }
            if let value = overrides[key] as? Bool { return value ? 1 : 0 }
            return fallback
        }
        func flag(_ key: String, _ fallback: Bool) -> Bool {
            if let value = overrides[key] as? Bool { return value }
            if let value = overrides[key] as? Int { return value != 0 }
            if let value = overrides[key] as? String { return ["1", "true", "yes"].contains(value.lowercased()) }
            return fallback
        }

        return RoomAbility(
            seatCount: int("seatCount", ability.seatCount),
            hasVideo: flag("hasVideo", ability.hasVideo),
            hasMicUp: flag("hasMicUp", ability.hasMicUp),
            hasPk: flag("hasPk", ability.hasPk),
            hasAuction: flag("hasAuction", ability.hasAuction),
            hasKtv: flag("hasKtv", ability.hasKtv),
            hasPlanet: flag("hasPlanet", ability.hasPlanet),
            hasGame: flag("hasGame", ability.hasGame)
        )
    }
}
