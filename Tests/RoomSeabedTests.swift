import XCTest
@testable import JuxiuLive

final class RoomSeabedTests: XCTestCase {

    // MARK: - 模型解析

    func testGameConfigParsing() {
        let config = SeabedGameConfig(JSONObject([
            "oceanDewNum": "88",
            "seabedList": [
                [
                    "id": "1001",
                    "name": "海藻",
                    "image": "https://example.com/seaweed.png",
                    "sort": 1,
                    "multiple": 3,
                    "bl": 1.25,
                    "userBetDewNum": 12
                ],
                [
                    "id": "1002",
                    "name": "珊瑚",
                    "image": "https://example.com/coral.png",
                    "sort": 2,
                    "multiple": 5,
                    "bl": "0.5",
                    "userBetDewNum": 0
                ],
                [
                    "id": "null",
                    "name": "无效项"
                ]
            ]
        ]))

        XCTAssertEqual(config.oceanDewNum, 88)
        XCTAssertEqual(config.species.count, 2)

        let first = config.species[0]
        XCTAssertEqual(first.id, "1001")
        XCTAssertEqual(first.name, "海藻")
        XCTAssertEqual(first.imageURL, "https://example.com/seaweed.png")
        XCTAssertEqual(first.sort, 1)
        XCTAssertEqual(first.multiple, 3)
        XCTAssertEqual(first.bl, 1.25, accuracy: 0.001)
        XCTAssertEqual(first.userBetDewNum, 12)

        let second = config.species[1]
        XCTAssertEqual(second.id, "1002")
        XCTAssertEqual(second.multiple, 5)
        XCTAssertEqual(second.bl, 0.5, accuracy: 0.001)
        XCTAssertEqual(second.userBetDewNum, 0)
    }

    func testStatusParsing() {
        let status = SeabedStatus(JSONObject([
            "isOpen": 1,
            "canBet": "1",
            "countdownTime": 45,
            "seabedId": 7,
            "seabedName": "珊瑚",
            "seabedImage": "https://example.com/coral.png"
        ]))

        XCTAssertEqual(status.isOpen, 1)
        XCTAssertEqual(status.canBet, 1)
        XCTAssertEqual(status.countdownTime, 45)
        XCTAssertEqual(status.seabedId, "7")
        XCTAssertEqual(status.seabedName, "珊瑚")
        XCTAssertEqual(status.seabedImage, "https://example.com/coral.png")
        XCTAssertTrue(status.isGameOpen)
        XCTAssertTrue(status.allowsBet)

        let closed = SeabedStatus(JSONObject([
            "isOpen": 0,
            "canBet": 0,
            "countdownTime": -5,
            "seabedId": "null"
        ]))
        XCTAssertFalse(closed.isGameOpen)
        XCTAssertFalse(closed.allowsBet)
        XCTAssertEqual(closed.countdownTime, 0)
        XCTAssertNil(closed.seabedId)
    }

    func testBatchBetResponseParsing() {
        let result = SeabedBatchBetResult(JSONObject([
            "success": true,
            "message": "追加下注成功",
            "remainingDewNum": "9",
            "betRecordList": [
                ["id": "r1", "seabedId": "1001", "seabedName": "海藻", "dewNum": 15],
                ["id": "r2", "seabedId": "1002", "seabedName": "珊瑚", "dewNum": 2]
            ]
        ]))

        XCTAssertTrue(result.success)
        XCTAssertEqual(result.message, "追加下注成功")
        XCTAssertEqual(result.remainingDewNum, 9)
        XCTAssertEqual(result.betRecordList.count, 2)
        XCTAssertEqual(result.betRecordList[0].id, "r1")
        XCTAssertEqual(result.betRecordList[0].seabedId, "1001")
        XCTAssertEqual(result.betRecordList[0].seabedName, "海藻")
        XCTAssertEqual(result.betRecordList[0].dewNum, 15)
    }

    func testRewardSignalParsing() {
        let signal = SeabedRewardSignal(JSONObject([
            "cmd": "sync_seabed_rewards",
            "seabedId": 1002,
            "secondNum": "60",
            "dewDropToDiamond": "10"
        ]))

        XCTAssertEqual(signal?.seabedId, "1002")
        XCTAssertEqual(signal?.secondNum, 60)
        XCTAssertEqual(signal?.dewdropToDiamond, 10)

        let normalized = SeabedRewardSignal(JSONObject([
            "seabedId": " 1002.0 ",
            "dewdropToDiamond": 20
        ]))
        XCTAssertEqual(normalized?.seabedId, "1002")
        XCTAssertEqual(normalized?.dewdropToDiamond, 20)

        XCTAssertNil(SeabedRewardSignal(JSONObject(["seabedId": "null"])))
        XCTAssertNil(SeabedRewardSignal(JSONObject([:])))

        let manual = SeabedRewardSignal(seabedId: "1001",
                                        secondNum: 0,
                                        dewdropToDiamond: 5)
        XCTAssertEqual(manual.seabedId, "1001")
        XCTAssertEqual(manual.dewdropToDiamond, 5)
    }

    func testConsumeRecordParsing() {
        let record = SeabedConsumeRecord(JSONObject([
            "logId": "log1",
            "time": "12.22 19:00",
            "lightSeabedName": "海藻",
            "lightSeabedImage": "https://example.com/seaweed.png",
            "isWin": 1,
            "dewNum": 12,
            "rewardIntegralNum": 900,
            "rewardGoodsList": [
                [
                    "goodsId": "g1",
                    "goodsName": "珍珠",
                    "goodsImage": "https://example.com/pearl.png",
                    "goodsPrice": 100,
                    "goodsNum": 9,
                    "totalPrice": 900
                ]
            ],
            "seabedList": [
                ["seabedId": "1001", "seabedName": "海藻", "seabedImage": "a.png", "dewNum": 12]
            ]
        ]))

        XCTAssertEqual(record.logId, "log1")
        XCTAssertEqual(record.time, "12.22 19:00")
        XCTAssertEqual(record.lightSeabedName, "海藻")
        XCTAssertEqual(record.lightSeabedImage, "https://example.com/seaweed.png")
        XCTAssertEqual(record.isWin, 1)
        XCTAssertEqual(record.dewNum, 12)
        XCTAssertEqual(record.rewardIntegralNum, 900)
        XCTAssertEqual(record.rewardGoodsList.count, 1)
        XCTAssertEqual(record.rewardGoodsList[0].goodsId, "g1")
        XCTAssertEqual(record.rewardGoodsList[0].goodsName, "珍珠")
        XCTAssertEqual(record.rewardGoodsList[0].goodsImage, "https://example.com/pearl.png")
        XCTAssertEqual(record.rewardGoodsList[0].goodsPrice, 100, accuracy: 0.001)
        XCTAssertEqual(record.rewardGoodsList[0].goodsNum, 9)
        XCTAssertEqual(record.rewardGoodsList[0].totalPrice, 900, accuracy: 0.001)
        XCTAssertEqual(record.seabedList.count, 1)
        XCTAssertEqual(record.seabedList[0].seabedId, "1001")
        XCTAssertEqual(record.seabedList[0].seabedName, "海藻")
        XCTAssertEqual(record.seabedList[0].seabedImage, "a.png")
        XCTAssertEqual(record.seabedList[0].dewNum, 12)
    }

    func testExploreRecordAndAnnouncementParsing() {
        let explore = SeabedExploreRecord(JSONObject([
            "id": "e1",
            "time": "12.22 19:00",
            "seabedId": "1001",
            "seabedName": "海藻",
            "seabedImage": "https://example.com/seaweed.png"
        ]))
        XCTAssertEqual(explore.id, "e1")
        XCTAssertEqual(explore.time, "12.22 19:00")
        XCTAssertEqual(explore.seabedId, "1001")
        XCTAssertEqual(explore.seabedName, "海藻")
        XCTAssertEqual(explore.seabedImage, "https://example.com/seaweed.png")

        let announcement = SeabedWinAnnouncement(JSONObject([
            "id": "w1",
            "userId": "u1",
            "nickname": "小明",
            "winIntegralNum": 900,
            "winTime": "2026-12-22 19:00:00",
            "goodsId": "g1",
            "goodsName": "珍珠",
            "goodsImage": "https://example.com/pearl.png",
            "goodsNum": 9
        ]))
        XCTAssertEqual(announcement.id, "w1")
        XCTAssertEqual(announcement.userId, "u1")
        XCTAssertEqual(announcement.nickname, "小明")
        XCTAssertEqual(announcement.winIntegralNum, 900)
        XCTAssertEqual(announcement.winTime, "2026-12-22 19:00:00")
        XCTAssertEqual(announcement.goodsId, "g1")
        XCTAssertEqual(announcement.goodsName, "珍珠")
        XCTAssertEqual(announcement.goodsImage, "https://example.com/pearl.png")
        XCTAssertEqual(announcement.goodsNum, 9)
    }

    func testGoodsAndReceiveDewParsing() {
        let goods = SeabedGoods(JSONObject([
            "id": "g1",
            "name": "探险礼物",
            "image": "https://example.com/gift.png",
            "price": "10.50"
        ]))
        XCTAssertEqual(goods.id, "g1")
        XCTAssertEqual(goods.name, "探险礼物")
        XCTAssertEqual(goods.imageURL, "https://example.com/gift.png")
        XCTAssertEqual(goods.price, 10.5, accuracy: 0.001)

        let response = SeabedReceiveDewResponse(JSONObject([
            "dewNum": 21,
            "giveId": "give1",
            "availableDewNum": 31
        ]))
        XCTAssertEqual(response.dewNum, 21)
        XCTAssertEqual(response.giveId, "give1")
        XCTAssertEqual(response.availableDewNum, 31)
    }

    // MARK: - 轮次

    func testRoundClockInitialAlignment() {
        let full = SeabedRoundClock.initial(countdown: 60)
        XCTAssertEqual(full?.phase, .betting)
        XCTAssertEqual(full?.seconds, 50)

        let midway = SeabedRoundClock.initial(countdown: 55)
        XCTAssertEqual(midway?.phase, .betting)
        XCTAssertEqual(midway?.seconds, 45)

        let nearEnd = SeabedRoundClock.initial(countdown: 10)
        XCTAssertEqual(nearEnd?.phase, .exploring)
        XCTAssertEqual(nearEnd?.seconds, 10)

        let exploring = SeabedRoundClock.initial(countdown: 5)
        XCTAssertEqual(exploring?.phase, .exploring)
        XCTAssertEqual(exploring?.seconds, 5)

        XCTAssertNil(SeabedRoundClock.initial(countdown: 0))
        XCTAssertNil(SeabedRoundClock.initial(countdown: -1))
    }

    func testRoundClockTransitions() {
        var clock = SeabedRoundClock()
        XCTAssertEqual(clock.phase, .idle)
        XCTAssertEqual(clock.countdownText, "等待下一轮")

        clock.enterBetting(seconds: 2)
        XCTAssertTrue(clock.canSubmit)
        XCTAssertEqual(clock.countdownText, "下注倒计时 00:02")
        XCTAssertEqual(clock.tick(), .ticking)
        XCTAssertEqual(clock.remaining, 1)
        XCTAssertEqual(clock.tick(), .enteredExploring)
        XCTAssertEqual(clock.phase, .exploring)
        XCTAssertEqual(clock.remaining, 10)
        XCTAssertFalse(clock.canSubmit)
        XCTAssertEqual(clock.countdownText, "探险中 10")

        for _ in 0..<9 {
            XCTAssertEqual(clock.tick(), .ticking)
        }
        XCTAssertEqual(clock.remaining, 1)
        XCTAssertEqual(clock.tick(), .exploreFinished)
        XCTAssertEqual(clock.phase, .idle)
        XCTAssertEqual(clock.remaining, 0)
        XCTAssertEqual(clock.tick(), .idle)
    }

    func testRoundClockEnterExploringClampsSeconds() {
        var clock = SeabedRoundClock()
        clock.enterExploring(seconds: 99)
        XCTAssertEqual(clock.remaining, 10)
        clock.enterBetting(seconds: 0)
        XCTAssertEqual(clock.remaining, 1)
    }

    // MARK: - 下注

    func testBetDraft() {
        var draft = SeabedBetDraft()
        XCTAssertEqual(draft.total, 0)
        XCTAssertEqual(draft.amount(for: "1001"), 0)

        draft.add(seabedId: " 1001 ", step: 10)
        XCTAssertEqual(draft.amount(for: "1001"), 10)

        draft.add(seabedId: "1001", step: 1995)
        XCTAssertEqual(draft.amount(for: "1001"), SeabedBetDraft.maxPerSpecies)

        draft.add(seabedId: "1001", step: 100)
        XCTAssertEqual(draft.amount(for: "1001"), 2000)

        draft.subtract(seabedId: "1001", step: 50)
        XCTAssertEqual(draft.amount(for: "1001"), 1950)

        draft.subtract(seabedId: "1001", step: 5000)
        XCTAssertEqual(draft.amount(for: "1001"), 0)

        draft.add(seabedId: "1002", step: 5)
        draft.add(seabedId: "1003", step: 7)
        XCTAssertEqual(draft.total, 12)

        let items = draft.items(orderedIds: ["1003", "1002", "1003"])
        XCTAssertEqual(items, [
            SeabedBetItem(seabedId: "1003", dewNum: 7),
            SeabedBetItem(seabedId: "1002", dewNum: 5)
        ])

        draft.clear()
        XCTAssertEqual(draft.total, 0)
        XCTAssertTrue(draft.items(orderedIds: ["1002", "1003"]).isEmpty)
    }

    func testBetValidation() {
        var draft = SeabedBetDraft()

        XCTAssertEqual(
            SeabedBetValidator.validate(draft: draft,
                                        phase: .betting,
                                        canBet: true,
                                        isGameOpen: true,
                                        availableDew: 10),
            .empty
        )

        draft.add(seabedId: "1001", step: 5)

        XCTAssertEqual(
            SeabedBetValidator.validate(draft: draft,
                                        phase: .betting,
                                        canBet: true,
                                        isGameOpen: true,
                                        availableDew: 5),
            .ok
        )
        XCTAssertEqual(
            SeabedBetValidator.validate(draft: draft,
                                        phase: .betting,
                                        canBet: true,
                                        isGameOpen: true,
                                        availableDew: nil),
            .ok
        )
        XCTAssertEqual(
            SeabedBetValidator.validate(draft: draft,
                                        phase: .betting,
                                        canBet: true,
                                        isGameOpen: true,
                                        availableDew: 4),
            .exceedsBalance(available: 4)
        )
        XCTAssertEqual(
            SeabedBetValidator.validate(draft: draft,
                                        phase: .exploring,
                                        canBet: true,
                                        isGameOpen: true,
                                        availableDew: 10),
            .unavailable
        )
        XCTAssertEqual(
            SeabedBetValidator.validate(draft: draft,
                                        phase: .betting,
                                        canBet: false,
                                        isGameOpen: true,
                                        availableDew: 10),
            .unavailable
        )
        XCTAssertEqual(
            SeabedBetValidator.validate(draft: draft,
                                        phase: .betting,
                                        canBet: true,
                                        isGameOpen: false,
                                        availableDew: 10),
            .unavailable
        )
    }

    // MARK: - 开奖

    func testRewardCalculation() {
        XCTAssertEqual(SeabedRewardCalculator.winIntegral(dewNum: 10, multiple: 3, rate: 5), 150)
        XCTAssertEqual(SeabedRewardCalculator.winIntegral(dewNum: 0, multiple: 3, rate: 5), 0)
        XCTAssertEqual(SeabedRewardCalculator.winIntegral(dewNum: -1, multiple: 3, rate: 5), 0)
        XCTAssertEqual(SeabedRewardCalculator.winIntegral(dewNum: 2000, multiple: 100, rate: 10), 2_000_000)

        let winner = SeabedRewardSummary(
            winnerId: "1001",
            winnerName: "海藻",
            winnerImageURL: "a.png",
            multiple: 3,
            ownBetDewNum: 10,
            dewdropToDiamond: 5
        )
        XCTAssertTrue(winner.isWinner)
        XCTAssertEqual(winner.winIntegralNum, 150)

        let loser = SeabedRewardSummary(
            winnerId: "1002",
            winnerName: "珊瑚",
            winnerImageURL: nil,
            multiple: 5,
            ownBetDewNum: 0,
            dewdropToDiamond: 5
        )
        XCTAssertFalse(loser.isWinner)
        XCTAssertEqual(loser.winIntegralNum, 0)
    }

    // MARK: - 兑换 / 文案

    func testExchangeValidation() {
        XCTAssertEqual(SeabedExchangeValidator.parseQuantity("1"), 1)
        XCTAssertEqual(SeabedExchangeValidator.parseQuantity(" 5 "), 5)
        XCTAssertEqual(SeabedExchangeValidator.parseQuantity("10000"), 10000)
        XCTAssertNil(SeabedExchangeValidator.parseQuantity("0"))
        XCTAssertNil(SeabedExchangeValidator.parseQuantity("10001"))
        XCTAssertNil(SeabedExchangeValidator.parseQuantity("abc"))
        XCTAssertNil(SeabedExchangeValidator.parseQuantity("1.5"))
        XCTAssertNil(SeabedExchangeValidator.parseQuantity(""))

        XCTAssertEqual(SeabedExchangeValidator.totalPrice(unitPrice: 10.5, quantity: 3),
                       31.5,
                       accuracy: 0.001)
        XCTAssertEqual(SeabedExchangeValidator.totalPrice(unitPrice: 0, quantity: 3), 0)
        XCTAssertEqual(SeabedExchangeValidator.totalPrice(unitPrice: 10, quantity: 0), 0)
    }

    func testFormatters() {
        XCTAssertEqual(SeabedFormatter.mmss(0), "00:00")
        XCTAssertEqual(SeabedFormatter.mmss(50), "00:50")
        XCTAssertEqual(SeabedFormatter.mmss(65), "01:05")

        XCTAssertEqual(SeabedFormatter.consumeStatusText(0), "未参与")
        XCTAssertEqual(SeabedFormatter.consumeStatusText(1), "中奖")
        XCTAssertEqual(SeabedFormatter.consumeStatusText(2), "未中奖")
        XCTAssertEqual(SeabedFormatter.consumeStatusText(3), "等待揭晓")

        let announcement = SeabedWinAnnouncement(JSONObject([
            "nickname": "小明",
            "goodsName": "珍珠",
            "goodsNum": 2
        ]))
        XCTAssertEqual(SeabedFormatter.announcementText(announcement), "小明 获得 珍珠 ×2")

        XCTAssertEqual(SeabedFormatter.amount(10), "10")
        XCTAssertEqual(SeabedFormatter.amount(10.5), "10.5")
    }

    func testSeabedIdentifierNormalization() {
        XCTAssertEqual(SeabedID.normalize(" 1001 "), "1001")
        XCTAssertEqual(SeabedID.normalize("1001.0"), "1001")
        XCTAssertEqual(SeabedID.normalize("null"), "")
        XCTAssertEqual(SeabedID.normalize(nil), "")
        XCTAssertEqual(SeabedID.normalize("abc"), "abc")
    }
}
