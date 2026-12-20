import UIKit

/// 房间切换。
///
/// 上下滑切房的落地部分。之所以单独一个类型:
/// 切换需要同时处理「替换导航栈顶」「传递房间列表上下文」「避免栈无限增长」,
/// 放在 VC 里会让 `handlePan` 变成一个既判手势又管导航的地方。
enum RoomSwitcher {

    /// 切换到列表中的第 `index` 个房间。
    ///
    /// 用 `setViewControllers` **替换**栈顶而不是 push ——
    /// 否则连滑十次会压十层 VC,内存与返回栈都会失控。
    /// 这也是 Android 端复用同一个 Activity 的等价做法。
    static func switchTo(rooms: [RoomSummary],
                         index: Int,
                         in navigationController: UINavigationController?) {
        guard let navigationController,
              rooms.indices.contains(index) else { return }

        let room = rooms[index]
        guard !room.id.isEmpty else { return }

        let controller = RoomViewController(roomId: room.id, anchorUserId: room.anchorId)
        controller.hidesBottomBarWhenPushed = true
        controller.swipeContext = (rooms: rooms, index: index)

        var stack = navigationController.viewControllers
        guard !stack.isEmpty else { return }
        stack[stack.count - 1] = controller
        navigationController.setViewControllers(stack, animated: false)

        Log.uiLog("切换到房间 \(room.id)(\(index + 1)/\(rooms.count))")
    }
}
