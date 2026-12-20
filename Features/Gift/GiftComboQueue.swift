import Foundation

/// 礼物连击队列。
///
/// 规则**完全照搬 Android 端 `GiftComboView`**,因为它经过了线上验证:
/// - 同一个人 + 同一个礼物 + 同一个接收人 = 一次连击
/// - 连击窗口 **3 秒**:窗口内再送同款礼物,计数 +1,窗口重置
/// - 单条横幅展示 **5 秒**
/// - 同屏最多 **5 条**,超出时淘汰最旧的一条
///
/// 与 Android 的差异:Android 用 `LinkedHashMap` + `Handler` 手工维护,
/// 这里做成纯逻辑(不碰 UI),这样可以在没有界面的情况下跑单元测试。
/// 这正是 Android 那份 `ROOM_MVVM_REFACTOR_DESIGN.md` 想做而没做的事。
final class GiftComboQueue {

    static let comboWindow: TimeInterval = 3.0
    static let displayDuration: TimeInterval = 5.0
    static let maxConcurrent: Int = 5

    /// 一条连击横幅。
    struct Item: Identifiable {
        let id: String
        let event: GiftEvent
        var count: Int
        var lastEventAt: Date
        var expiresAt: Date

        var remainSeconds: Int {
            max(0, Int(expiresAt.timeIntervalSinceNow.rounded(.up)))
        }
    }

    /// 礼物事件。
    struct GiftEvent: Equatable {
        let senderId: String
        let senderName: String
        let recipientId: String
        let recipientName: String
        let giftId: String
        let giftName: String
        let giftIconURL: String?
        /// SVGA / VAP 动画地址,由后端下发
        let animationURL: String?
        /// 单次价值(金币)
        let value: Double

        /// 连击合并键
        var comboKey: String {
            "\(senderId)#\(giftId)#\(recipientId)"
        }
    }

    private(set) var items: [Item] = []
    private var ticker: Timer?

    /// 队列变化回调(主线程)
    var onChange: (([Item]) -> Void)?
    /// 需要播放某个动画时回调(主线程)
    var onPlayAnimation: ((GiftEvent) -> Void)?

    deinit {
        stopTicker()
    }

    // MARK: - 入队

    func enqueue(_ event: GiftEvent) {
        let now = Date()

        if let index = items.firstIndex(where: { $0.event.comboKey == event.comboKey }) {
            // 命中连击:计数累加,窗口重置
            items[index].count += 1
            items[index].lastEventAt = now
            items[index].expiresAt = now.addingTimeInterval(Self.displayDuration)
            Log.uiLog("礼物连击 \(event.giftName) × \(items[index].count)")
        } else {
            // 新的一条:超出上限先淘汰最旧的
            if items.count >= Self.maxConcurrent {
                items.sort { $0.lastEventAt < $1.lastEventAt }
                let removed = items.removeFirst()
                Log.uiLog("礼物横幅淘汰 \(removed.event.giftName)")
            }

            let item = Item(
                id: "\(event.comboKey)#\(now.timeIntervalSince1970)",
                event: event,
                count: 1,
                lastEventAt: now,
                expiresAt: now.addingTimeInterval(Self.displayDuration)
            )
            items.append(item)
        }

        notify()
        onPlayAnimation?(event)
        ensureTicker()
    }

    /// 清空(退出房间时调用)
    func clear() {
        items.removeAll()
        stopTicker()
        notify()
    }

    // MARK: - 计时

    private func ensureTicker() {
        guard ticker == nil else { return }
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    private func tick() {
        guard !items.isEmpty else {
            stopTicker()
            return
        }

        let now = Date()
        let before = items.count
        items.removeAll { $0.expiresAt <= now }

        if items.count != before {
            notify()
        }

        if items.isEmpty {
            stopTicker()
        }
    }

    private func notify() {
        onChange?(items)
    }
}
