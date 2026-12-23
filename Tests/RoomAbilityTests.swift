import XCTest
@testable import JuxiuLive

/// 房间能力模型的测试。
///
/// 这组测试的意义:把「8 种房型」的语义**锁定成可执行的断言**。
/// Android 端这些语义散落在 4 套 Adapter 和十几个 if-else 里,
/// 没人能说清「拍卖房到底能不能 PK」,改一个地方很容易踩坏另一个房型。
final class RoomAbilityTests: XCTestCase {

    // MARK: - 各房型

    func testVideoRoomHasNoSeats() {
        let ability = RoomAbilityResolver.resolve(roomType: 1)

        XCTAssertEqual(ability.seatCount, 0, "单人视频直播没有麦位")
        XCTAssertTrue(ability.hasVideo)
        XCTAssertFalse(ability.hasMicUp, "视频直播不允许观众上麦")
        XCTAssertEqual(ability.layout, .videoHero)
        XCTAssertFalse(ability.isAudioOnly)
    }

    func testVoiceRoomIsNineSeatsAudioOnly() {
        let ability = RoomAbilityResolver.resolve(roomType: 2)

        XCTAssertEqual(ability.seatCount, 9)
        XCTAssertFalse(ability.hasVideo)
        XCTAssertTrue(ability.hasMicUp)
        XCTAssertTrue(ability.hasPk)
        XCTAssertEqual(ability.layout, .voiceGrid)
        XCTAssertTrue(ability.isAudioOnly)
    }

    func testKtvRoomIsVoiceRoomPlusKtv() {
        let voice = RoomAbilityResolver.resolve(roomType: 2)
        let ktv = RoomAbilityResolver.resolve(roomType: 4)

        XCTAssertTrue(ktv.hasKtv, "KTV 房应开启伴奏能力")
        XCTAssertFalse(voice.hasKtv, "普通语音房不应有伴奏能力")
        // 除 KTV 与 PK 外,其余能力应与语音房一致
        XCTAssertEqual(ktv.seatCount, voice.seatCount)
        XCTAssertEqual(ktv.hasVideo, voice.hasVideo)
        XCTAssertEqual(ktv.hasMicUp, voice.hasMicUp)
    }

    func testAuctionRoomIsVoiceRoomPlusAuction() {
        let voice = RoomAbilityResolver.resolve(roomType: 2)
        let auction = RoomAbilityResolver.resolve(roomType: 100)

        XCTAssertTrue(auction.hasAuction, "拍卖房应开启竞拍能力")
        XCTAssertFalse(voice.hasAuction)
        XCTAssertEqual(auction.seatCount, voice.seatCount)
        XCTAssertEqual(auction.layout, .voiceGrid)
    }

    func testPlanetRoom() {
        let planet = RoomAbilityResolver.resolve(roomType: 8)

        XCTAssertTrue(planet.hasPlanet, "星球房应开启 CP 能力")
        XCTAssertFalse(planet.hasVideo, "星球房是语音房")
    }

    func testDuoRoomsUseDuoLayout() {
        for roomType in [7, 99] {
            let ability = RoomAbilityResolver.resolve(roomType: roomType)
            XCTAssertEqual(ability.seatCount, 2, "roomType \(roomType) 应为双人房")
            XCTAssertEqual(ability.layout, .duo, "roomType \(roomType) 应使用双人布局")
        }
    }

    // MARK: - 未知房型

    func testUnknownRoomTypeFallsBackToVoiceRoom() {
        let ability = RoomAbilityResolver.resolve(roomType: 12345)

        XCTAssertEqual(ability.seatCount, 9, "未知房型应降级为 9 麦语音房,而不是空视图")
        XCTAssertTrue(ability.hasMicUp)
    }

    // MARK: - 服务端覆盖

    func testServerOverrideTakesPriority() {
        let ability = RoomAbilityResolver.resolve(
            roomType: 2,
            serverOverrides: ["seatCount": 6, "hasKtv": true, "hasPk": false]
        )

        XCTAssertEqual(ability.seatCount, 6)
        XCTAssertTrue(ability.hasKtv)
        XCTAssertFalse(ability.hasPk)
        // 未覆盖的字段保持房型默认值
        XCTAssertTrue(ability.hasMicUp)
    }

    func testServerOverrideAcceptsStringValues() {
        // 后端从 zb_config 读出来的一律是字符串
        let ability = RoomAbilityResolver.resolve(
            roomType: 2,
            serverOverrides: ["hasAuction": "1", "seatCount": "4"]
        )

        XCTAssertTrue(ability.hasAuction)
        XCTAssertEqual(ability.seatCount, 4)
    }

    // MARK: - 布局推导

    func testLayoutDerivation() {
        let videoWithSeats = RoomAbility(seatCount: 9, hasVideo: true, hasMicUp: true,
                                         hasPk: false, hasAuction: false, hasKtv: false,
                                         hasPlanet: false, hasGame: false)
        XCTAssertEqual(videoWithSeats.layout, .videoWithSeats)

        let duo = RoomAbility(seatCount: 2, hasVideo: false, hasMicUp: true,
                              hasPk: false, hasAuction: false, hasKtv: false,
                              hasPlanet: false, hasGame: false)
        XCTAssertEqual(duo.layout, .duo)
    }
}

/// 麦位集合的测试。
final class SeatCollectionTests: XCTestCase {

    private func seat(_ index: Int, user: String?) -> SeatModel {
        SeatModel(JSONObject([
            "barleyNum": index,
            "userId": user ?? "",
            "nickname": user == nil ? "" : "用户\(user!)"
        ]))
    }

    func testEmptySeatsAreFilled() {
        // 后端只返回有人的麦位,视图需要固定 9 个格子
        let collection = SeatCollection(seats: [seat(0, user: "a"), seat(3, user: "b")], seatCount: 9)

        XCTAssertEqual(collection.seats.count, 9)
        XCTAssertEqual(collection.occupiedCount, 2)
        XCTAssertFalse(collection.seats[0].isEmpty)
        XCTAssertTrue(collection.seats[1].isEmpty)
        XCTAssertFalse(collection.seats[3].isEmpty)
    }

    func testOutOfRangeSeatsAreDropped() {
        let collection = SeatCollection(
            seats: [seat(0, user: "a"), seat(99, user: "ghost")],
            seatCount: 9
        )

        XCTAssertEqual(collection.seats.count, 9)
        XCTAssertEqual(collection.occupiedCount, 1, "越界麦位应被丢弃")
    }

    func testZeroSeatCountReturnsEmpty() {
        let collection = SeatCollection(seats: [seat(0, user: "a")], seatCount: 0)
        XCTAssertTrue(collection.seats.isEmpty)
    }

    func testVolumeUpdate() {
        var collection = SeatCollection(seats: [seat(0, user: "a")], seatCount: 9)
        collection.updateVolume(userId: "a", volume: 80)

        XCTAssertEqual(collection.seat(for: "a")?.volume, 80)
    }

    func testHostIsSeatZero() {
        let collection = SeatCollection(seats: [seat(0, user: "anchor")], seatCount: 9)
        XCTAssertTrue(collection.seats[0].isHost)
        XCTAssertFalse(collection.seats[1].isHost)
    }

    func testSeatRoleParsesUserIdentity() {
        let host = SeatModel(JSONObject(["barleyNum": 0, "userId": "u1", "userIdentity": 0]))
        let admin = SeatModel(JSONObject(["barleyNum": 1, "userId": "u2", "userIdentity": 1]))
        let audience = SeatModel(JSONObject(["barleyNum": 2, "userId": "u3", "userIdentity": 2]))

        XCTAssertEqual(host.role, .host)
        XCTAssertEqual(admin.role, .admin)
        XCTAssertEqual(audience.role, .audience)
    }
}
