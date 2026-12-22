import Foundation

extension API {

    /// 安卓仅声明、未在页面引用的扩展游戏接口。
    /// 路径来自线上 Swagger;iOS 补服务封装与「游戏扩展」页。
    enum GameExtras {
        static let buyIdentity = "bill/integralBill/buyIdentity"
        static let extractNum = "direct/directFinishingExtract/getExtractNum"
        static let extractList = "direct/directFinishingExtract/list"
        static let miningDetail = "direct/directFinishingExtract/miningDetail"
        static let lakeJackpot = "direct/directFinishingGoods/lakeJackpot"
        static let lakeLottery = "direct/directFinishingGoods/lakeLottery"
        static let miningJackpot = "direct/directFinishingGoods/miningJackpot"
        static let miningLottery = "direct/directFinishingGoods/miningLottery"
        static let fishAddBet = "game/gameFishStore/addFishBet"
        static let fishCoinsBet = "game/gameFishStore/coinsBet"
        static let fishExchange = "game/gameFishStore/exchangeGoods"
        static let fishNum = "game/gameFishStore/getFishNum"
        static let fishMyBet = "game/gameFishStore/myFishBet"
        static let fishStore = "game/gameFishStore/storeList"
        static let fishUpdateBet = "game/gameFishStore/updateFishBet"
        static let guiziList = "game/gameGuizi/list"
        static let guiziNum = "game/gameGuiziGoods/getNum"
        static let guiziKill = "game/gameGuiziGoods/killJapanese"
        static let guiziKillTwo = "game/gameGuiziGoods/killJapaneseTwo"
        static let guiziRecords = "game/gameGuiziRecord/list"
    }
}

enum GameExtrasService {

    // MARK: - 狼人杀身份

    static func buyIdentity(identity: String, integralNum: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.GameExtras.buyIdentity,
                method: .get,
                parameters: Endpoint.params(
                    ("identity", identity),
                    ("integralNum", integralNum)
                )
            )
        )
    }

    // MARK: - 挖矿 / 捞月湖

    static func fetchExtractNum(type: Int) async throws -> Int {
        let value = try await APIClient.shared.request(
            Endpoint(
                path: API.GameExtras.extractNum,
                method: .get,
                parameters: Endpoint.params(("type", type))
            ),
            as: FlexibleInt.self
        )
        return value.value
    }

    static func fetchExtractList(type: Int) async throws -> [JSONObject] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.GameExtras.extractList,
                method: .get,
                parameters: Endpoint.params(("type", type))
            ),
            as: [JSONObject].self
        ) ?? []
        return items
    }

    static func fetchMiningDetail(roomId: String, type: Int) async throws -> JSONObject {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.GameExtras.miningDetail,
                method: .get,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("type", type)
                )
            ),
            as: JSONObject.self
        )
        return raw ?? JSONObject([:])
    }

    static func fetchLakeJackpot() async throws -> [JSONObject] {
        let page = try await APIClient.shared.request(
            Endpoint(path: API.GameExtras.lakeJackpot, method: .post),
            as: PageResult<JSONObject>.self
        )
        return page.items
    }

    static func lakeLottery(roomId: String, num: Int) async throws -> [JSONObject] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.GameExtras.lakeLottery,
                method: .post,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("num", num)
                )
            ),
            as: [JSONObject].self
        ) ?? []
        return items
    }

    static func fetchMiningJackpot(type: Int) async throws -> [JSONObject] {
        let page = try await APIClient.shared.request(
            Endpoint(
                path: API.GameExtras.miningJackpot,
                method: .post,
                parameters: Endpoint.params(("type", type))
            ),
            as: PageResult<JSONObject>.self
        )
        return page.items
    }

    static func miningLottery(roomId: String, num: Int, type: Int) async throws -> [JSONObject] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.GameExtras.miningLottery,
                method: .post,
                parameters: Endpoint.params(
                    ("directId", roomId),
                    ("num", num),
                    ("type", type)
                )
            ),
            as: [JSONObject].self
        ) ?? []
        return items
    }

    // MARK: - 小猫钓鱼

    static func fetchFishNum() async throws -> Int {
        do {
            let raw = try await APIClient.shared.request(
                Endpoint(path: API.GameExtras.fishNum, method: .get),
                as: JSONObject.self
            )
            return raw.int("fishNum", "num", "value") ?? 0
        } catch {
            let value = try await APIClient.shared.request(
                Endpoint(path: API.GameExtras.fishNum, method: .get),
                as: FlexibleInt.self
            )
            return value.value
        }
    }

    static func fetchFishStore(page: Int = 1, pageSize: Int = 20) async throws -> [JSONObject] {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.GameExtras.fishStore,
                method: .get,
                parameters: Endpoint.params(
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return result.items
    }

    static func fetchMyFishBets() async throws -> [JSONObject] {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(path: API.GameExtras.fishMyBet, method: .post),
            as: JSONObject.self
        )
        guard let raw, !raw.isEmpty else { return [] }
        if let rows = raw.array("rows", "list", "data") { return rows }
        return [raw]
    }

    static func addFishBet(pointNum: Int, type: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.GameExtras.fishAddBet,
                method: .post,
                parameters: Endpoint.params(
                    ("pointNum", pointNum),
                    ("type", type)
                )
            )
        )
    }

    static func coinsBet(pointNum: Int, type: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.GameExtras.fishCoinsBet,
                method: .post,
                parameters: Endpoint.params(
                    ("pointNum", pointNum),
                    ("type", type)
                )
            )
        )
    }

    static func updateFishBet(id: String, pointNum: Int, type: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.GameExtras.fishUpdateBet,
                method: .post,
                parameters: Endpoint.params(
                    ("id", id),
                    ("pointNum", pointNum),
                    ("type", type)
                )
            )
        )
    }

    static func exchangeFishGoods(storeId: String, goodsNum: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.GameExtras.fishExchange,
                method: .post,
                parameters: Endpoint.params(
                    ("storeId", storeId),
                    ("goodsNum", goodsNum)
                )
            )
        )
    }

    // MARK: - 杀鬼子

    static func fetchGuiziList() async throws -> [JSONObject] {
        let items = try await APIClient.shared.requestOptional(
            Endpoint(path: API.GameExtras.guiziList, method: .get),
            as: [JSONObject].self
        ) ?? []
        return items
    }

    static func fetchGuiziNum() async throws -> JSONObject {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(path: API.GameExtras.guiziNum, method: .get),
            as: JSONObject.self
        )
        return raw ?? JSONObject([:])
    }

    static func killJapanese(guiziId: String) async throws -> JSONObject {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.GameExtras.guiziKill,
                method: .get,
                parameters: Endpoint.params(("guiziId", guiziId))
            ),
            as: JSONObject.self
        )
        return raw ?? JSONObject([:])
    }

    static func killJapaneseTwo(guiziId: String) async throws -> JSONObject {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.GameExtras.guiziKillTwo,
                method: .get,
                parameters: Endpoint.params(("guiziId", guiziId))
            ),
            as: JSONObject.self
        )
        return raw ?? JSONObject([:])
    }

    static func fetchGuiziRecords(page: Int = 1, pageSize: Int = 20) async throws -> [JSONObject] {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.GameExtras.guiziRecords,
                method: .get,
                parameters: Endpoint.params(
                    ("pageNum", page),
                    ("pageSize", pageSize)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return result.items
    }
}
