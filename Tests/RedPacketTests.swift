import XCTest
@testable import JuxiuLive

final class RedPacketTests: XCTestCase {

    func testParse() {
        let packet = RedPacket(JSONObject([
            "id": "p1",
            "directId": "r1",
            "userId": "u1",
            "quantity": 5,
            "integralNum": 10,
            "countDown": 3,
            "participation": 0,
            "nickname": "主播A",
            "avatar": "https://example.com/a.png",
            "startTime": 1_700_000_000_000,
            "currentTime": 1_699_999_940_000
        ]))
        XCTAssertEqual(packet.id, "p1")
        XCTAssertEqual(packet.quantity, 5)
        XCTAssertEqual(packet.integralNum, 10)
        XCTAssertEqual(packet.countDown, 3)
        XCTAssertEqual(packet.nickname, "主播A")
        XCTAssertEqual(packet.startTime, 1_700_000_000_000)
        XCTAssertFalse(packet.isPasswordMode)
        XCTAssertEqual(packet.remainingSeconds(nowMillis: 1_699_999_940_000), 60)
        XCTAssertFalse(packet.isExpired(nowMillis: 1_699_999_940_000))
        XCTAssertTrue(packet.isExpired(nowMillis: 1_700_000_100_000))
    }

    func testPasswordMode() {
        let packet = RedPacket(JSONObject([
            "id": "p2",
            "participation": 1,
            "command": "恭喜发财",
            "integralNum": 6,
            "quantity": 3
        ]))
        XCTAssertTrue(packet.isPasswordMode)
        XCTAssertEqual(packet.methodTitle, "口令红包")
        XCTAssertEqual(packet.command, "恭喜发财")
        XCTAssertEqual(packet.countText, "6 星币 · 3 个")
    }

    func testFormValidation() {
        var form = RedPacketForm()
        XCTAssertNotNil(RedPacketValidator.validate(form))

        form.amount = 10
        form.quantity = 5
        XCTAssertNil(RedPacketValidator.validate(form))

        form.mode = .password
        XCTAssertEqual(RedPacketValidator.validate(form), .passwordRequired)

        form.password = "1234"
        XCTAssertNil(RedPacketValidator.validate(form))

        form.amount = 0
        XCTAssertEqual(RedPacketValidator.validate(form), .invalidAmount)
    }

    func testPasswordMatch() {
        XCTAssertTrue(RedPacketValidator.validatePassword(" 1234 ", expected: "1234"))
        XCTAssertFalse(RedPacketValidator.validatePassword("1234", expected: "5678"))
        XCTAssertTrue(RedPacketValidator.validatePassword("anything", expected: ""))
    }

    func testFlexibleDouble() throws {
        let number = try JSONDecoder().decode(FlexibleDouble.self,
                                              from: Data("12.5".utf8))
        XCTAssertEqual(number.value, 12.5)
        let text = try JSONDecoder().decode(FlexibleDouble.self,
                                            from: Data("\"8.8\"".utf8))
        XCTAssertEqual(text.value, 8.8)
    }

    func testCountdownTitles() {
        XCTAssertEqual(RedPacketCountdown.allCases.map(\.rawValue), [1, 3, 5])
        XCTAssertEqual(RedPacketCountdown.fiveMinutes.title, "5 分钟")
    }
}
