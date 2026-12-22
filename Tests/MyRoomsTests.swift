import XCTest
@testable import JuxiuLive

final class MyRoomsTests: XCTestCase {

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

    func testBroadcastRecordParsing() {
        let day = BroadcastRecordDay(JSONObject([
            "dayDate": "2026-12-22",
            "recordList": [
                [
                    "directId": "r1",
                    "onlineNumber": 10,
                    "airTime": "2026-12-22 20:00:00",
                    "sowingTime": "2026-12-22 21:30:00",
                    "newFans": 3,
                    "gold": 20.5,
                    "duration": 5400,
                    "durationStr": "01:30:00"
                ]
            ]
        ]))

        XCTAssertEqual(day.dayDate, "2026-12-22")
        XCTAssertEqual(day.records.count, 1)
        let record = day.records[0]
        XCTAssertEqual(record.directId, "r1")
        XCTAssertEqual(record.onlineNumber, 10)
        XCTAssertEqual(record.newFans, 3)
        XCTAssertEqual(record.gold, 20.5)
        XCTAssertEqual(record.timeRange, "20:00:00-21:30:00")
        XCTAssertEqual(record.durationText, "01:30:00")
    }

    func testDurationFallback() {
        let record = BroadcastRecordRow(JSONObject(["duration": 3661]))
        XCTAssertEqual(record.durationText, "01:01:01")
    }

    func testRangeBounds() {
        let now = date("2026-12-22 16:00:00")
        let today = BroadcastRecordRange.today.bounds(now: now, calendar: calendar)
        XCTAssertEqual(today.start, "2026-12-22")
        XCTAssertEqual(today.end, "2026-12-22")

        let week = BroadcastRecordRange.week.bounds(now: now, calendar: calendar)
        XCTAssertEqual(week.start, "2026-12-16")
        XCTAssertEqual(week.end, "2026-12-22")

        let month = BroadcastRecordRange.month.bounds(now: now, calendar: calendar)
        XCTAssertEqual(month.start, "2026-11-23")
        XCTAssertEqual(month.end, "2026-12-22")

        let all = BroadcastRecordRange.all.bounds(now: now, calendar: calendar)
        XCTAssertEqual(all.start, "")
        XCTAssertEqual(all.end, "2026-12-22")
    }
}
