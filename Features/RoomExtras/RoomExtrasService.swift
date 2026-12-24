import Foundation

/// 房间扩展能力网络层。
///
/// 所有路径都来自 `RoomExtrasEndpoints.swift`，参数名与后端 Controller 签名对齐。
/// 这里只做 HTTP 与 JSON → 模型的转换，权限判断留给页面层（后端多数接口
/// 本身也没做角色校验，不能把安全感寄托在接口上）。
enum RoomExtrasService {

    // MARK: - 房间背景

    /// `direct/directSeeding/backdropList`（POST，`pageNum / pageSize`）。
    ///
    /// 源码与线上 Swagger 都是 POST。若部署版本的方法不同而返回 404/405，
    /// 回退到 `direct/directBackdrop/list`（GET，Android 实际使用的
    /// `URL_ROOM_BACKGROUND_PAGE`，本套后端同样真实存在）。
    static func fetchBackdrops(page: Int,
                               pageSize: Int) async throws -> (items: [RoomBackdrop], total: Int) {
        let parameters = Endpoint.params(
            ("pageNum", page),
            ("pageSize", pageSize)
        )
        let candidates: [Endpoint] = [
            Endpoint(path: API.RoomBackdrop.list, parameters: parameters),
            Endpoint(path: API.RoomBackdrop.fallbackList, method: .get, parameters: parameters)
        ]

        var lastError: Error?
        for endpoint in candidates {
            do {
                let result = try await APIClient.shared.request(
                    endpoint,
                    as: PageResult<JSONObject>.self
                )
                return (result.items.map(RoomBackdrop.init), result.count)
            } catch let error as APIError {
                guard case let .http(status, _) = error,
                      status == 404 || status == 405 else {
                    throw error
                }
                Log.warn("背景列表 \(endpoint.method.rawValue) \(endpoint.path) 不可用（HTTP \(status)），尝试下一个")
                lastError = error
            }
        }
        if let lastError {
            throw lastError
        }
        throw APIError.invalidURL
    }

    /// 从房间详情补当前背景 id。房间详情本身是已有接口，这里只读取
    /// `directBackdropId`，不会加入在线列表（`joinRoom = 0`）。
    static func fetchCurrentBackdropId(roomId: String) async throws -> String? {
        let raw = try await APIClient.shared.request(
            Endpoint(path: API.Live.roomDetail,
                     parameters: Endpoint.params(
                        ("directSeedingId", roomId),
                        ("joinRoom", 0)
                     )),
            as: JSONObject.self
        )
        return raw.string("directBackdropId", "backdropId")
    }

    /// `direct/directSeeding/setBackdrop`（POST，`directSeedingId / directBackdropId`）。
    static func setBackdrop(roomId: String, backdropId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomBackdrop.set,
                     parameters: Endpoint.params(
                        ("directSeedingId", roomId),
                        ("directBackdropId", backdropId)
                     ))
        )
    }

    // MARK: - 房间音乐

    /// 我的音乐库。`music/music/musicList`（GET）。
    static func fetchMusicLibrary(roomId: String,
                                  page: Int = 1,
                                  pageSize: Int = 99) async throws -> (items: [RoomMusicTrack], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.RoomMusic.library,
                     method: .get,
                     parameters: Endpoint.params(
                        ("pageNum", page),
                        ("pageSize", pageSize),
                        ("directId", roomId)
                     )),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(RoomMusicTrack.init), result.count)
    }

    /// 直播间播放列表。`music/music/playMusicList`（GET）。
    static func fetchMusicPlaylist(roomId: String,
                                   page: Int = 1,
                                   pageSize: Int = 99) async throws -> (items: [RoomMusicTrack], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.RoomMusic.playlist,
                     method: .get,
                     parameters: Endpoint.params(
                        ("pageNum", page),
                        ("pageSize", pageSize),
                        ("directId", roomId)
                     )),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(RoomMusicTrack.init), result.count)
    }

    /// 当前播放。`music/music/playMusicDetail`（GET，可能返回空 data）。
    static func fetchCurrentMusic(roomId: String) async throws -> RoomMusicTrack? {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(path: API.RoomMusic.current,
                     method: .get,
                     parameters: Endpoint.params(("directId", roomId))),
            as: JSONObject.self
        )
        return raw.map(RoomMusicTrack.init)
    }

    static func addMusicToPlaylist(roomId: String, musicIds: [String]) async throws {
        guard !musicIds.isEmpty else { return }
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomMusic.addToPlaylist,
                     parameters: Endpoint.params(
                        ("musicIds", musicIds.joined(separator: ",")),
                        ("directId", roomId)
                     ))
        )
    }

    /// 移除播放列表记录，参数是 `MusicPlay.id`。
    static func removeMusicFromPlaylist(playlistIds: [String]) async throws {
        guard !playlistIds.isEmpty else { return }
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomMusic.removeFromPlaylist,
                     parameters: Endpoint.params(
                        ("musicIds", playlistIds.joined(separator: ","))
                     ))
        )
    }

    /// 开始/切换播放，参数是播放列表记录 id。
    static func startMusic(playlistId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomMusic.start,
                     parameters: Endpoint.params(("musicId", playlistId)))
        )
    }

    /// 0 停止，2 暂停。
    static func stopMusic(roomId: String, pause: Bool) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomMusic.stop,
                     parameters: Endpoint.params(
                        ("directId", roomId),
                        ("playStatus", pause ? 2 : 0)
                     ))
        )
    }

    /// 把本地音乐加入我的音乐库。`musicUrl` 必须是先上传后的可访问地址。
    /// 删除音乐库歌曲(POST `musicIds`)。
    static func deleteMusic(musicIds: [String]) async throws {
        guard !musicIds.isEmpty else { return }
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.RoomMusic.deleteMusic,
                method: .post,
                parameters: Endpoint.params(("musicIds", musicIds.joined(separator: ",")))
            )
        )
    }

    static func addMusic(name: String,
                         url: String,
                         singer: String,
                         musicNum: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomMusic.addMusic,
                     parameters: Endpoint.params(
                        ("musicName", name),
                        ("musicUrl", url),
                        ("singer", singer),
                        ("musicNum", musicNum)
                     ))
        )
    }

    // MARK: - KTV 点歌

    static func fetchKTVSongs(roomId: String,
                              page: Int = 1,
                              pageSize: Int = 99) async throws -> (items: [RoomKTVSong], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.RoomKTV.songs,
                     method: .get,
                     parameters: Endpoint.params(
                        ("pageNum", page),
                        ("pageSize", pageSize),
                        ("directId", roomId)
                     )),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(RoomKTVSong.init), result.count)
    }

    static func fetchKTVOrders(roomId: String,
                               page: Int = 1,
                               pageSize: Int = 99) async throws -> (items: [RoomKTVOrder], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.RoomKTV.orders,
                     method: .get,
                     parameters: Endpoint.params(
                        ("pageNum", page),
                        ("pageSize", pageSize),
                        ("directId", roomId)
                     )),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(RoomKTVOrder.init), result.count)
    }

    static func addKTVSong(roomId: String, name: String, price: Double) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomKTV.addSong,
                     parameters: Endpoint.params(
                        ("name", name),
                        ("price", Self.amountString(price)),
                        ("directId", roomId)
                     ))
        )
    }

    static func editKTVSong(id: String,
                             roomId: String,
                             name: String,
                             price: Double) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomKTV.editSong,
                     parameters: Endpoint.params(
                        ("id", id),
                        ("name", name),
                        ("price", Self.amountString(price)),
                        ("directId", roomId)
                     ))
        )
    }

    static func deleteKTVSong(id: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomKTV.deleteSong,
                     parameters: Endpoint.params(("id", id)))
        )
    }

    /// 点歌下单。会按歌曲价格扣钻，调用前页面必须二次确认。
    static func orderSong(roomId: String, songId: String, toUserId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomKTV.order,
                     parameters: Endpoint.params(
                        ("originalId", songId),
                        ("directId", roomId),
                        ("toUserId", toUserId)
                     ))
        )
    }

    static func startSinging(orderId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomKTV.startSing,
                     parameters: Endpoint.params(("originalClickId", orderId)))
        )
    }

    static func stopSinging(orderId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomKTV.stopSing,
                     parameters: Endpoint.params(("originalClickId", orderId)))
        )
    }

    static func raiseSongPrice(orderId: String, roomId: String, amount: Double) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomKTV.raisePrice,
                     parameters: Endpoint.params(
                        ("originalClickId", orderId),
                        ("directId", roomId),
                        ("addDiamondNum", Self.amountString(amount))
                     ))
        )
    }

    // MARK: - 用户节目单 / 歌单

    static func fetchPrograms(kind: RoomProgramKind,
                              page: Int = 1,
                              pageSize: Int = 99) async throws -> (items: [RoomProgramItem], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.RoomProgram.list,
                     method: .get,
                     parameters: Endpoint.params(
                        ("pageNum", page),
                        ("pageSize", pageSize),
                        ("type", kind.rawValue)
                     )),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(RoomProgramItem.init), result.count)
    }

    static func addProgram(name: String, kind: RoomProgramKind) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomProgram.add,
                     parameters: Endpoint.params(
                        ("name", name),
                        ("type", kind.rawValue)
                     ))
        )
    }

    static func editProgram(id: String, name: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomProgram.edit,
                     parameters: Endpoint.params(
                        ("originalId", id),
                        ("name", name)
                     ))
        )
    }

    static func deleteProgram(id: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomProgram.delete,
                     parameters: Endpoint.params(("id", id)))
        )
    }

    // MARK: - 竞拍 / 拍拍

    static func fetchAuctions(roomId: String,
                              page: Int = 1,
                              pageSize: Int = 50) async throws -> (items: [RoomAuctionItem], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.RoomAuction.list,
                     method: .get,
                     parameters: Endpoint.params(
                        ("directId", roomId),
                        ("pageNum", page),
                        ("pageSize", pageSize)
                     )),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(RoomAuctionItem.init), result.count)
    }

    /// 无进行中的竞拍时后端返回 `success(data = null)`。
    static func fetchCurrentAuction(roomId: String) async throws -> RoomAuctionItem? {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(path: API.RoomAuction.detail,
                     parameters: Endpoint.params(("directId", roomId))),
            as: JSONObject.self
        )
        return raw.map(RoomAuctionItem.init)
    }

    static func fetchAuctionRanks(patApplyId: String,
                                  page: Int = 1,
                                  pageSize: Int = 50) async throws -> (items: [RoomAuctionRank], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.RoomAuction.ranks,
                     parameters: Endpoint.params(
                        ("patApplyId", patApplyId),
                        ("pageNum", page),
                        ("pageSize", pageSize)
                     )),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(RoomAuctionRank.init), result.count)
    }

    static func startAuction(patApplyId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomAuction.start,
                     parameters: Endpoint.params(("patApplyId", patApplyId)))
        )
    }

    static func stopAuction(roomId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomAuction.stop,
                     parameters: Endpoint.params(("directId", roomId)))
        )
    }

    static func deleteAuction(patApplyId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomAuction.delete,
                     parameters: Endpoint.params(("patApplyId", patApplyId)))
        )
    }

    static func fetchAuctionDurations() async throws -> [RoomAuctionDuration] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.RoomAuction.durations, method: .get),
            as: JSONArrayPayload.self
        )
        return payload.items.map(RoomAuctionDuration.init)
    }

    static func fetchAuctionGifts() async throws -> [RoomAuctionGift] {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.Gift.list,
                     method: .get,
                     parameters: Endpoint.params(
                        ("giftType", 1),
                        ("pageNum", 1),
                        ("pageSize", 100)
                     )),
            as: PageResult<JSONObject>.self
        )
        return result.items.map(RoomAuctionGift.init).filter(\.canSend)
    }

    static func fetchAuctionRelations() async throws -> [RoomRelationOption] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.RoomRelation.list,
                     method: .get,
                     parameters: Endpoint.params(("type", 2))),
            as: JSONArrayPayload.self
        )
        return payload.items.map(RoomRelationOption.init)
    }

    static func saveAuctionRelation(name: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomRelation.save,
                     method: .get,
                     parameters: Endpoint.params(
                        ("type", 2),
                        ("name", name)
                     ))
        )
    }

    static func initiateAuction(roomId: String,
                                relationId: String,
                                dayNum: Int,
                                auctionDuration: Int,
                                giftId: String,
                                giftNum: Int) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomAuction.initiate,
                     parameters: Endpoint.params(
                        ("directId", roomId),
                        ("type", 1),
                        ("relationId", relationId),
                        ("dayNum", dayNum),
                        ("auctionDuration", auctionDuration),
                        ("giftId", giftId),
                        ("giftNum", giftNum)
                     ))
        )
    }

    // MARK: - 牵手 / 良缘

    static func fetchHeartRelations(keyword: String,
                                    page: Int = 1,
                                    pageSize: Int = 50) async throws -> (items: [RoomHeartRelation], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(path: API.RoomHeart.list,
                     parameters: Endpoint.params(
                        ("pageNum", page),
                        ("pageSize", pageSize),
                        ("keyword", keyword)
                     )),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(RoomHeartRelation.init), result.count)
    }

    /// 删除一条良缘关系。`direct/directHeartRate/deleteHeartRate(goodFateId)`。
    static func deleteHeartRelation(goodFateId: String) async throws {
        guard !goodFateId.isEmpty else {
            throw APIError.business(code: -1, message: "关系数据缺少 ID")
        }
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomHeart.delete,
                     parameters: Endpoint.params(("goodFateId", goodFateId)))
        )
    }

    // MARK: - 房型

    static func fetchRoomTypes() async throws -> [RoomTypeOption] {
        do {
            let payload = try await APIClient.shared.request(
                Endpoint(path: API.RoomType.businessList, method: .get),
                as: JSONArrayPayload.self
            )
            return payload.items.map(RoomTypeOption.init)
        } catch {
            // 旧接口 businessTypelist 不可用时回退到安卓 SelectRoomTypeActivity
            // 使用的 direct/directSeedingType/list。
            Log.warn("businessTypelist 失败,回退 directSeedingType/list:\(error.localizedDescription)")
            return try await RoomManageService.fetchRoomTypeList()
        }
    }

    static func fetchRoomTags() async throws -> [RoomTagOption] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Live.tags,
                     method: .get,
                     parameters: Endpoint.params(
                        ("pageNum", 1),
                        ("pageSize", 99)
                     )),
            as: JSONArrayPayload.self
        )
        return payload.items.map(RoomTagOption.init)
    }

    static func updateRoomType(roomId: String,
                               typeId: String,
                               tagId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomType.update,
                     method: .get,
                     parameters: Endpoint.params(
                        ("directId", roomId),
                        ("typeId", typeId),
                        ("tagId", tagId)
                     ))
        )
    }

    static func toDuet(roomId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomType.toDuet,
                     method: .get,
                     parameters: Endpoint.params(("directId", roomId)))
        )
    }

    static func toKTV(roomId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomType.toKtv,
                     method: .get,
                     parameters: Endpoint.params(("directId", roomId)))
        )
    }

    static func toAuctionRoom(roomId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomType.toPat,
                     method: .get,
                     parameters: Endpoint.params(("directId", roomId)))
        )
    }

    static func toRegularRoom(roomId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomType.toRegular,
                     method: .get,
                     parameters: Endpoint.params(("directId", roomId)))
        )
    }

    static func toMarryRoom(roomId: String, toUserIds: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomType.toMarry,
                     method: .get,
                     parameters: Endpoint.params(
                        ("directId", roomId),
                        ("toUserIds", toUserIds)
                     ))
        )
    }

    // MARK: - 游戏 / 清屏

    static func fetchGames() async throws -> [RoomGameItem] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.RoomGame.list, method: .get),
            as: JSONArrayPayload.self
        )
        return payload.items.map(RoomGameItem.init)
    }

    static func clearScreen(roomId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomScreen.clear,
                     parameters: Endpoint.params(("directSeedingId", roomId)))
        )
    }

    static func clearAllGiftNum(roomId: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.RoomScreen.clearGiftNum,
                     parameters: Endpoint.params(("directSeedingId", roomId)))
        )
    }

    // MARK: - 工具

    /// 后端的金额字段是 BigDecimal，统一用 ASCII 小数点提交。
    static func amountString(_ value: Double) -> String {
        String(format: "%.2f", value)
    }
}
