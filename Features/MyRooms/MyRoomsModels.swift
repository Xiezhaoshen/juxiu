import Foundation

/// 开播记录里的一天(`DirectLiveVO`),下面挂多条直播记录。
struct BroadcastRecordDay: Equatable {
    let dayDate: String
    let records: [BroadcastRecordRow]

    init(_ raw: JSONObject) {
        dayDate = raw.string("dayDate", "day_date") ?? ""
        records = (raw.array("recordList", "record_list") ?? []).map(BroadcastRecordRow.init)
    }
}

/// 单条开播记录(`DirectLiveRecordVO`)。
struct BroadcastRecordRow: Equatable {
    let directId: String
    let onlineNumber: Int
    let airTime: String
    let sowingTime: String
    let newFans: Int
    let gold: Double
    let duration: Int
    let durationStr: String

    init(_ raw: JSONObject) {
        directId = raw.string("directId", "direct_id") ?? ""
        onlineNumber = raw.int("onlineNumber", "online_number") ?? 0
        airTime = raw.string("airTime", "air_time") ?? ""
        sowingTime = raw.string("sowingTime", "sowing_time") ?? ""
        newFans = raw.int("newFans", "new_fans") ?? 0
        gold = raw.double("gold") ?? 0
        duration = raw.int("duration") ?? 0
        durationStr = raw.string("durationStr", "duration_str") ?? ""
    }

    /// "HH:mm:ss-HH:mm:ss",后端给的是完整日期时间字符串。
    var timeRange: String {
        let start = Self.timePart(airTime)
        let end = Self.timePart(sowingTime)
        if start.isEmpty && end.isEmpty { return "" }
        return "\(start)-\(end)"
    }

    var durationText: String {
        if !durationStr.isEmpty { return durationStr }
        let seconds = max(0, duration)
        return String(format: "%02d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
    }

    private static func timePart(_ text: String) -> String {
        if let range = text.range(of: " ") {
            let part = String(text[range.upperBound...])
            return part.count >= 8 ? String(part.prefix(8)) : part
        }
        return text
    }
}

/// 开播记录筛选:与安卓日期区间相对齐的常用档位(需要传 startTime/endTime 两个 yyyy-MM-dd)。
enum BroadcastRecordRange: Int, CaseIterable {
    case today
    case week
    case month
    case all

    var title: String {
        switch self {
        case .today: return "今日"
        case .week: return "近 7 天"
        case .month: return "近 30 天"
        case .all: return "全部"
        }
    }

    func bounds(now: Date = Date(), calendar: Calendar = .current) -> (start: String, end: String) {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"

        let end = formatter.string(from: now)
        let start: String
        switch self {
        case .today:
            start = formatter.string(from: now)
        case .week:
            start = formatter.string(from: calendar.date(byAdding: .day, value: -6, to: now) ?? now)
        case .month:
            start = formatter.string(from: calendar.date(byAdding: .day, value: -29, to: now) ?? now)
        case .all:
            start = ""
        }
        return (start, end)
    }
}
