import XCTest
@testable import JuxiuLive

/// 私信纯模型测试。
///
/// 会话列表与气泡时间的边界(今天 / 昨天 / 跨年)很容易写错,
/// 又不需要 IM SDK 就能验证,所以单独覆盖。
final class ChatModelsTests: XCTestCase {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ string: String) -> Date {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.date(from: string)!
    }

    // MARK: - 时间

    func testTodayShowsHourAndMinute() {
        let now = date("2026-12-22 14:30:00")
        XCTAssertEqual(
            ChatTimeFormatter.display(date("2026-12-22 09:05:00"), now: now, calendar: calendar),
            "09:05"
        )
    }

    func testYesterdayShowsPrefixAndTime() {
        let now = date("2026-12-22 14:30:00")
        XCTAssertEqual(
            ChatTimeFormatter.display(date("2026-12-21 23:59:00"), now: now, calendar: calendar),
            "昨天 23:59"
        )
    }

    func testSameYearShowsMonthDay() {
        let now = date("2026-12-22 14:30:00")
        XCTAssertEqual(
            ChatTimeFormatter.display(date("2026-12-01 08:00:00"), now: now, calendar: calendar),
            "12-01 08:00"
        )
    }

    func testPreviousYearIncludesYear() {
        let now = date("2026-12-22 14:30:00")
        XCTAssertEqual(
            ChatTimeFormatter.display(date("2025-12-01 08:00:00"), now: now, calendar: calendar),
            "2025-12-01 08:00"
        )
    }

    func testFirstMessageAlwaysShowsTime() {
        XCTAssertTrue(ChatTimeFormatter.shouldShowTime(
            previous: nil,
            current: date("2026-12-22 09:05:00")
        ))
    }

    func testTimeThreshold() {
        let current = date("2026-12-22 09:10:00")
        XCTAssertFalse(ChatTimeFormatter.shouldShowTime(
            previous: current.addingTimeInterval(-299),
            current: current
        ))
        XCTAssertTrue(ChatTimeFormatter.shouldShowTime(
            previous: current.addingTimeInterval(-300),
            current: current
        ))
    }

    // MARK: - 预览

    func testTextPreviewCollapsesNewlines() {
        let message = PrivateChatMessage(
            id: "m1",
            peerId: "u1",
            isSelf: false,
            timestamp: Date(),
            kind: .text(" 你好\n世界 ")
        )
        XCTAssertEqual(message.previewText, "你好 世界")
    }

    func testEmptyTextPreview() {
        let message = PrivateChatMessage(
            id: "m2",
            peerId: "u1",
            isSelf: true,
            timestamp: Date(),
            kind: .text(" \n ")
        )
        XCTAssertEqual(message.previewText, "[空消息]")
    }

    func testImagePreview() {
        let message = PrivateChatMessage(
            id: "m3",
            peerId: "u1",
            isSelf: false,
            timestamp: Date(),
            kind: .image(remoteURL: "https://example.com/a.jpg", localPath: nil)
        )
        XCTAssertEqual(message.previewText, "[图片]")
    }
}
