import Foundation

/// 房间背景音乐的播放状态。
///
/// 安卓端背景音乐走 `TRTCAudioEffectManager`(`TRTCAudioManagerUtils`),把
/// 主播端播放的歌通过 TRTC 混音推到远端。这里用同一套 `TXAudioEffectManager`
/// 接口,`start_play` / `stop_play` 信令由 `RoomViewController` 转发进来。
/// 所以:
/// - 主播/任意用户点歌后,服务端发 `start_play`,所有端都会调用同一套播放逻辑;
/// - 主播端的 BGM `publish = true`,观众能通过 TRTC 音频流听到;
/// - 观众端虽然也在本地播放,但不发布,不会二次混音。
final class RoomMusicPlayback {

    static let shared = RoomMusicPlayback()

    private(set) var current: RoomMusicTrack?
    /// 0 停止 / 1 播放中 / 2 暂停
    private(set) var status: Int = 0

    /// 播放状态变化回调;页面用它刷新 UI。
    var onChange: ((RoomMusicTrack?, Int) -> Void)?

    /// 是否由本端实际发声。安卓 `BaseRoomView` 只在 `userIdentity == 0`(房主)
    /// 时调用 `TRTCAudioManagerUtils`,观众只更新 UI、不本地播放(否则会与
    /// TRTC 远端流叠加成回声)。
    var isRoomHost = false

    /// 安卓端 `musicId` 为 60。
    private let musicId: Int32 = 60

    private init() {}

    // MARK: - 信令入口

    func handleStart(_ track: RoomMusicTrack) {
        guard let rawURL = track.musicURL, !rawURL.isEmpty else {
            Log.warn("房间音乐 \(track.name) 缺少 musicUrl")
            return
        }

        // 同一首正在播时,重复的 start_play 信令只刷新信息,不重启。
        if status == 1, current?.id == track.id {
            current = track.settingPlayStatus(1)
            notify()
            return
        }

        if isRoomHost {
            LiveService.shared.startBGM(url: rawURL, id: musicId)
            // 与安卓 TRTCAudioManagerUtils 默认值一致:背景音量 60。
            LiveService.shared.setBGMVolume(id: musicId, playout: 60, publish: 60)
        }
        current = track.settingPlayStatus(1)
        status = 1
        notify()
    }

    func handleStop(playStatus: Int) {
        if playStatus == 2 {
            pause()
        } else {
            stop()
        }
    }

    func pause() {
        guard current != nil, status != 0 else { return }
        if isRoomHost { LiveService.shared.pauseBGM(id: musicId) }
        status = 2
        current = current?.settingPlayStatus(2)
        notify()
    }

    func resume() {
        guard let current else { return }
        if isRoomHost { LiveService.shared.resumeBGM(id: musicId) }
        status = 1
        self.current = current.settingPlayStatus(1)
        notify()
    }

    func stop() {
        if isRoomHost { LiveService.shared.stopBGM(id: musicId) }
        status = 0
        if current != nil {
            current = nil
            notify()
        }
    }

    /// 退出房间时调用:停 BGM 并把状态清干净。
    func reset() {
        if isRoomHost { LiveService.shared.stopBGM(id: musicId) }
        isRoomHost = false
        status = 0
        let hadCurrent = current != nil
        current = nil
        if hadCurrent { notify() }
    }

    private func notify() {
        let track = current
        let state = status
        DispatchQueue.main.async { [weak self] in
            self?.onChange?(track, state)
        }
    }
}
