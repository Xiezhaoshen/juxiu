import XCTest
@testable import JuxiuLive

/// 礼物连击队列的单元测试。
///
/// 为什么优先给这个类写测试:
/// 它是直播间的**核心交互逻辑**(3 秒连击窗口 / 5 秒展示 / 同屏最多 5 条),
/// 而这些数字是照搬 Android `GiftComboView` 的线上规则。
/// 一旦 iOS 侧写错,现象是「礼物数字不对」或「横幅堆满屏幕」,
/// 靠人工点很难覆盖,必须用测试锁住。
final class GiftComboQueueTests: XCTestCase {

    private func makeEvent(sender: String = "u1",
                           gift: String = "g100",
                           recipient: String = "u2") -> GiftComboQueue.GiftEvent {
        GiftComboQueue.GiftEvent(
            senderId: sender,
            senderName: "送礼人",
            recipientId: recipient,
            recipientName: "主播",
            giftId: gift,
            giftName: "玫瑰",
            giftIconURL: nil,
            animationURL: nil,
            value: 10
        )
    }

    func testSameGiftAccumulatesWithinWindow() {
        let queue = GiftComboQueue()

        queue.enqueue(makeEvent())
        queue.enqueue(makeEvent())
        queue.enqueue(makeEvent())

        XCTAssertEqual(queue.items.count, 1, "同一个人送同一个礼物应合并为一条")
        XCTAssertEqual(queue.items.first?.count, 3, "连击数应为 3")
    }

    func testDifferentGiftsDoNotMerge() {
        let queue = GiftComboQueue()

        queue.enqueue(makeEvent(gift: "g100"))
        queue.enqueue(makeEvent(gift: "g200"))

        XCTAssertEqual(queue.items.count, 2, "不同礼物不应合并")
    }

    func testDifferentRecipientsDoNotMerge() {
        let queue = GiftComboQueue()

        queue.enqueue(makeEvent(recipient: "u2"))
        queue.enqueue(makeEvent(recipient: "u3"))

        XCTAssertEqual(queue.items.count, 2, "不同接收人不应合并")
    }

    func testConcurrentLimitIsFive() {
        let queue = GiftComboQueue()

        for index in 0..<8 {
            queue.enqueue(makeEvent(sender: "u\(index)"))
        }

        XCTAssertEqual(queue.items.count, GiftComboQueue.maxConcurrent,
                       "同屏最多 \(GiftComboQueue.maxConcurrent) 条,超出应淘汰最旧的")
    }

    func testEvictsOldestWhenExceedingLimit() {
        let queue = GiftComboQueue()

        for index in 0..<6 {
            queue.enqueue(makeEvent(sender: "u\(index)"))
        }

        let senders = queue.items.map { $0.event.senderId }
        XCTAssertFalse(senders.contains("u0"), "最早的一条应被淘汰")
        XCTAssertTrue(senders.contains("u5"), "最新的一条应保留")
    }

    func testClearRemovesEverything() {
        let queue = GiftComboQueue()
        queue.enqueue(makeEvent())
        queue.clear()

        XCTAssertTrue(queue.items.isEmpty)
    }

    func testOnChangeFires() {
        let queue = GiftComboQueue()
        var callCount = 0
        queue.onChange = { _ in callCount += 1 }

        queue.enqueue(makeEvent())
        queue.enqueue(makeEvent())

        XCTAssertEqual(callCount, 2, "每次入队都应通知 UI 刷新")
    }
}
