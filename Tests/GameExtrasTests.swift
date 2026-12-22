import XCTest
@testable import JuxiuLive

final class GameExtrasTests: XCTestCase {

    func testFishPaths() {
        XCTAssertEqual(API.GameExtras.fishAddBet, "game/gameFishStore/addFishBet")
        XCTAssertEqual(API.GameExtras.fishCoinsBet, "game/gameFishStore/coinsBet")
        XCTAssertEqual(API.GameExtras.fishExchange, "game/gameFishStore/exchangeGoods")
        XCTAssertEqual(API.GameExtras.fishNum, "game/gameFishStore/getFishNum")
        XCTAssertEqual(API.GameExtras.fishMyBet, "game/gameFishStore/myFishBet")
        XCTAssertEqual(API.GameExtras.fishStore, "game/gameFishStore/storeList")
        XCTAssertEqual(API.GameExtras.fishUpdateBet, "game/gameFishStore/updateFishBet")
    }

    func testGuiziPaths() {
        XCTAssertEqual(API.GameExtras.guiziList, "game/gameGuizi/list")
        XCTAssertEqual(API.GameExtras.guiziNum, "game/gameGuiziGoods/getNum")
        XCTAssertEqual(API.GameExtras.guiziKill, "game/gameGuiziGoods/killJapanese")
        XCTAssertEqual(API.GameExtras.guiziKillTwo, "game/gameGuiziGoods/killJapaneseTwo")
        XCTAssertEqual(API.GameExtras.guiziRecords, "game/gameGuiziRecord/list")
    }

    func testFinishingAndIdentityPaths() {
        XCTAssertEqual(API.GameExtras.buyIdentity, "bill/integralBill/buyIdentity")
        XCTAssertEqual(API.GameExtras.extractNum, "direct/directFinishingExtract/getExtractNum")
        XCTAssertEqual(API.GameExtras.extractList, "direct/directFinishingExtract/list")
        XCTAssertEqual(API.GameExtras.miningDetail, "direct/directFinishingExtract/miningDetail")
        XCTAssertEqual(API.GameExtras.lakeJackpot, "direct/directFinishingGoods/lakeJackpot")
        XCTAssertEqual(API.GameExtras.lakeLottery, "direct/directFinishingGoods/lakeLottery")
        XCTAssertEqual(API.GameExtras.miningJackpot, "direct/directFinishingGoods/miningJackpot")
        XCTAssertEqual(API.GameExtras.miningLottery, "direct/directFinishingGoods/miningLottery")
    }
}
