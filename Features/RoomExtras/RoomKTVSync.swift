import Foundation

/// KTV 点歌/演唱状态变化的轻量通知。
///
/// 服务端 `startSing` / `stopSing` 会往房间群 (`hzyy+roomId`) 发
/// `start_sing` / `stop_sing` 自定义消息。`RoomViewController` 收到后
/// 通过这里通知当前打开的 `RoomKTVViewController` 刷新已点列表与“正在唱”。
final class RoomKTVSync {

    static let shared = RoomKTVSync()

    var onChange: ((String?) -> Void)?

    private init() {}

    func notify(originalClickId: String?) {
        DispatchQueue.main.async { [weak self] in
            self?.onChange?(originalClickId)
        }
    }
}
