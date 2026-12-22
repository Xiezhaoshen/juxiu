import XCTest
@testable import JuxiuLive

final class RankingExtrasTests: XCTestCase {

    func testGuildRankParsing() {
        let entry = GuildRankEntry(JSONObject([
            "rank": 1,
            "unionId": "u1",
            "name": "星辰公会",
            "avatar": "https://example.com/a.png",
            "rankIntegralNum": 1234.5
        ]))
        XCTAssertEqual(entry.rank, 1)
        XCTAssertEqual(entry.unionId, "u1")
        XCTAssertEqual(entry.name, "星辰公会")
        XCTAssertEqual(entry.score, 1234.5)
        XCTAssertEqual(entry.scoreText, "1234.50")
    }

    func testGuildRankFallback() {
        let entry = GuildRankEntry(JSONObject(["id": "u2", "unionName": "公A", "integralNum": 9]))
        XCTAssertEqual(entry.unionId, "u2")
        XCTAssertEqual(entry.name, "公A")
        XCTAssertEqual(entry.score, 9)
    }

    func testHourRankParsing() {
        let entry = HourRankEntry(JSONObject([
            "directId": "r1",
            "directTitle": "聊天室",
            "directUserId": "u9",
            "directUserName": "主播A",
            "directUserAvatar": "https://example.com/h.png",
            "rank": 2,
            "integralNum": 55.5,
            "hourDate": "2026-12-22 16"
        ]))
        XCTAssertEqual(entry.directId, "r1")
        XCTAssertEqual(entry.userId, "u9")
        XCTAssertEqual(entry.userName, "主播A")
        XCTAssertEqual(entry.rank, 2)
        XCTAssertEqual(entry.integralNum, 55.5)
        XCTAssertEqual(entry.hourDate, "2026-12-22 16")
    }

    func testHourTypes() {
        XCTAssertEqual(HourRankType.allCases.map(\.rawValue), [1, 2])
        XCTAssertEqual(HourRankType.live.title, "直播")
        XCTAssertEqual(HourRankType.voice.title, "语聊房")
    }
}
