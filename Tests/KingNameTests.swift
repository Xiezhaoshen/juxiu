import XCTest
@testable import JuxiuLive

/// 修改称号:校验与状态解析。
final class KingNameTests: XCTestCase {

    func testEndpointPathAndParams() {
        XCTAssertEqual(API.KingName.setKingName, "user/userExtend/setKingName")
    }

    func testValidator() {
        XCTAssertEqual(KingNameValidator.error(""), .empty)
        XCTAssertEqual(KingNameValidator.error("   "), .empty)
        XCTAssertNil(KingNameValidator.error("国王"))
        XCTAssertNil(KingNameValidator.error("abcd"))
        XCTAssertEqual(KingNameValidator.error("abcde"), .tooLong)
        XCTAssertEqual(KingNameValidator.normalized("  国王  "), "国王")
    }

    func testStatusPrefersCurrentPeerage() {
        let center = JSONObject([
            "kingName": "老王",
            "peerageId": "p2"
        ])
        let peerages = [
            JSONObject([
                "id": "p1", "name": "国王", "isKing": 1, "isBuy": 1,
                "kingDegreeNum": 1
            ]),
            JSONObject([
                "id": "p2", "name": "帝皇", "isKing": 1, "isBuy": 1,
                "kingDegreeNum": 2
            ])
        ]

        let status = KingNameStatus.resolve(center: center, peerages: peerages)
        XCTAssertEqual(status.currentKingName, "老王")
        XCTAssertEqual(status.titleName, "帝皇")
        XCTAssertEqual(status.remainingChanges, 2)
        XCTAssertTrue(status.hasKingPrivilege)
        XCTAssertTrue(status.canEdit)
        XCTAssertTrue(status.tipsText.contains("帝皇"))
    }

    func testStatusBlocksWhenNoPrivilegeOrNoChances() {
        let noPrivilege = KingNameStatus.resolve(
            center: JSONObject([:]), peerages: [JSONObject(["isKing": 0, "kingDegreeNum": 2])]
        )
        XCTAssertFalse(noPrivilege.hasKingPrivilege)
        XCTAssertFalse(noPrivilege.canEdit)
        XCTAssertTrue(noPrivilege.tipsText.contains("没有可设置"))

        let usedUp = KingNameStatus.resolve(
            center: JSONObject(["kingName": "老王"]),
            peerages: [JSONObject(["id": "p1", "name": "国王", "isKing": 1, "isBuy": 1, "kingDegreeNum": 0])]
        )
        XCTAssertTrue(usedUp.hasKingPrivilege)
        XCTAssertFalse(usedUp.canEdit)
        XCTAssertTrue(usedUp.tipsText.contains("续费"))
    }

    func testStatusReadsNestedUserExtend() {
        let center = JSONObject([
            "userExtend": ["kingName": "帝皇大人", "peerageId": "p1"]
        ])
        let status = KingNameStatus.resolve(
            center: center,
            peerages: [JSONObject(["id": "p1", "name": "帝皇", "isKing": 1, "kingDegreeNum": 3])]
        )
        XCTAssertEqual(status.currentKingName, "帝皇大人")
        XCTAssertEqual(status.titleName, "帝皇")
        XCTAssertEqual(status.remainingChanges, 3)
    }
}
