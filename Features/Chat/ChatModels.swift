import Foundation

/// 一条私信消息。
///
/// 这里刻意不复用腾讯 IM 的 `V2TIMMessage`:模型与 SDK 解耦后,
/// 时间 / 预览文案这类纯逻辑可以在没有 Pod 的环境里跑单测。
struct PrivateChatMessage: Equatable {

    enum Kind: Equatable {
        case text(String)
        case image(remoteURL: String?, localPath: String?)
    }

    let id: String
    /// 会话对端用户 ID。单聊里双方看到的 `userID` 都是对方。
    let peerId: String
    let isSelf: Bool
    let timestamp: Date
    let kind: Kind

    /// 会话列表里最后一条消息的预览。
    var previewText: String {
        switch kind {
        case .text(let value):
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "[空消息]" : trimmed.replacingOccurrences(of: "\n", with: " ")
        case .image:
            return "[图片]"
        }
    }
}

/// 私信会话摘要。
struct PrivateChatConversation: Equatable {
    let id: String
    let peerId: String
    let title: String
    let avatarURL: String?
    let lastMessage: String
    let lastDate: Date?
    let unreadCount: Int
}

/// 聊天时间展示。
///
/// 与消息中心不同,聊天气泡旁的时间需要精确到分钟:
/// 今天 `HH:mm`,昨天 `昨天 HH:mm`,更早带日期。
enum ChatTimeFormatter {

    static func display(_ date: Date,
                        now: Date = Date(),
                        calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone

        if calendar.isDate(date, inSameDayAs: now) {
            formatter.dateFormat = "HH:mm"
            return formatter.string(from: date)
        }

        if let yesterday = calendar.date(byAdding: .day,
                                          value: -1,
                                          to: calendar.startOfDay(for: now)),
           calendar.isDate(date, inSameDayAs: yesterday) {
            formatter.dateFormat = "HH:mm"
            return "昨天 " + formatter.string(from: date)
        }

        if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
            formatter.dateFormat = "MM-dd HH:mm"
        } else {
            formatter.dateFormat = "yyyy-MM-dd HH:mm"
        }
        return formatter.string(from: date)
    }

    /// 两条消息相隔超过阈值时,给后一条显示时间。
    static func shouldShowTime(previous: Date?,
                               current: Date,
                               threshold: TimeInterval = 300) -> Bool {
        guard let previous else { return true }
        return current.timeIntervalSince(previous) >= threshold
    }
}
