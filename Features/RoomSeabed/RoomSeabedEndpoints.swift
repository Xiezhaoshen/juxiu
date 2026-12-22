import Foundation

/// 海底探险接口常量。
///
/// 路径、HTTP 方法与参数名逐条对照后端
/// `RestGameSeabedController`（`/api/v1/game/gameSeabed`）：
/// - `getGameConfig`、`gameStatus`、`consumeRecord`、`exploreRecord`、
///   `winAnnouncement` 是 **GET**
/// - `batchBet` 的 body 是 JSON，用 `Endpoint(jsonBody:)`
/// - `getGoods`、`receiveDew` 是表单 POST
///
/// 后端另有 `GET extractRewards`，它是服务端定时结算入口，
/// 客户端不应调用（Android 端也没有调用点），因此这里不声明常量。
extension API {

    enum Seabed {
        static let gameConfig = "game/gameSeabed/getGameConfig"
        static let gameStatus = "game/gameSeabed/gameStatus"
        static let batchBet = "game/gameSeabed/batchBet"
        static let consumeRecord = "game/gameSeabed/consumeRecord"
        static let exploreRecord = "game/gameSeabed/exploreRecord"
        static let winAnnouncement = "game/gameSeabed/winAnnouncement"
        static let goods = "game/gameSeabed/getGoods"
        static let receiveDew = "game/gameSeabed/receiveDew"
    }
}
