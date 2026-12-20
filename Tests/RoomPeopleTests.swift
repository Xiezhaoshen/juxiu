import XCTest
@testable import JuxiuLive

/// 榜单表格的测试。
///
/// 核心是「补齐名次」这条逻辑:后端返回的数组常常没有 rank 字段,
/// 前端如果直接拿数组下标当名次,分页拼接时就会错位。
final class RankTableTests: XCTestCase {

    private func entry(_ dict: [String: Any]) -> RankEntry {
        RankEntry(JSONObject(dict))
    }

    func testRankFilledSequentiallyWhenMissing() {
        let table = RankTable(rawEntries: [
            entry(["userId": "a", "integralNum": 300]),
            entry(["userId": "b", "integralNum": 200]),
            entry(["userId": "c", "integralNum": 100])
        ])

        XCTAssertEqual(table.entries.map(\.rank), [1, 2, 3])
    }

    func testServerRankIsPreserved() {
        let table = RankTable(rawEntries: [
            entry(["userId": "a", "rank": 1]),
            entry(["userId": "b", "rank": 1]),   // 并列第一
            entry(["userId": "c", "rank": 3])
        ])

        XCTAssertEqual(table.entries.map(\.rank), [1, 1, 3],
                       "服务端明确给了并列名次时应保留,不要改成 1/2/3")
    }

    func testMixedRankAndNoRank() {
        let table = RankTable(rawEntries: [
            entry(["userId": "a", "rank": 5]),
            entry(["userId": "b"])                 // 缺 rank,应接在 5 后面
        ])

        XCTAssertEqual(table.entries.map(\.rank), [5, 6])
    }

    func testPodiumAndRest() {
        let table = RankTable(rawEntries: (0..<5).map { index in
            entry(["userId": "u\(index)", "integralNum": 100 - index])
        })

        XCTAssertEqual(table.podium.count, 3)
        XCTAssertEqual(table.rest.count, 2)
        XCTAssertEqual(table.podium.first?.userId, "u0")
    }

    func testEmptyTable() {
        let table = RankTable(rawEntries: [])
        XCTAssertTrue(table.isEmpty)
        XCTAssertTrue(table.podium.isEmpty)
        XCTAssertTrue(table.rest.isEmpty)
    }

    func testScoreFormatting() {
        XCTAssertEqual(entry(["integralNum": 300]).scoreText, "300")
        XCTAssertEqual(entry(["integralNum": 12345]).scoreText, "1.2万")
        XCTAssertEqual(entry(["score": 0]).scoreText, "0")
    }
}

/// 观众排序的测试
final class RoomViewerTests: XCTestCase {

    private func viewer(_ dict: [String: Any]) -> RoomViewer {
        RoomViewer(JSONObject(dict))
    }

    func testSortWeightOrder() {
        let host = viewer(["userId": "h", "userIdentity": 0])
        let admin = viewer(["userId": "a", "userIdentity": 1])
        let onSeat = viewer(["userId": "s", "isWheat": true])
        let audience = viewer(["userId": "u"])

        XCTAssertLessThan(host.sortWeight, admin.sortWeight)
        XCTAssertLessThan(admin.sortWeight, onSeat.sortWeight)
        XCTAssertLessThan(onSeat.sortWeight, audience.sortWeight)
    }

    func testRoleDerivation() {
        XCTAssertEqual(viewer(["userIdentity": 0]).role, .host)
        XCTAssertEqual(viewer(["userIdentity": 1]).role, .admin)
        XCTAssertEqual(viewer([:]).role, .audience)
    }

    func testNicknameFallback() {
        XCTAssertEqual(viewer([:]).nickname, "观众", "缺昵称时不能显示空白")
    }
}
