import UIKit

/// 上下滑切房的判定。
///
/// 对应 Android `ChatRoomActivity.switchRoomBySwipe`:
/// `GestureDetector.onFling` 阈值 **160px**、速度 **900**,
/// 且房主不参与切换(`userIdentity == 0` 直接返回)。
///
/// 抽成纯函数的原因:这类「手势 → 行为」的判断写在 View 里就没法测,
/// 而它的 bug 表现是「轻轻一划就切走了」或「怎么划都不动」,
/// 两种都很难靠人工回归覆盖到所有边界。
enum SwipeSwitchDecider {

    /// 位移阈值(点)。低于它视为误触。
    static let translationThreshold: CGFloat = 160
    /// 速度阈值(点/秒)。快速轻扫即使位移不够也应触发。
    ///
    /// 这条是 iOS 上必须加的:Android 的 `onFling` 本身就是「速度事件」,
    /// 而 iOS 的 pan 手势两者都给。只判位移会让快速轻扫失效,
    /// 那恰恰是用户最常用的切房手势。
    static let velocityThreshold: CGFloat = 900

    enum Direction: Equatable {
        case previous
        case next
        case none
    }

    /// - Parameters:
    ///   - translationY: 竖直位移。**向下滑为正**(UIKit 坐标)
    ///   - velocityY: 竖直速度,正负同位移
    ///   - hasPrevious: 是否有上一个房间
    ///   - hasNext: 是否有下一个房间
    ///   - canSwipe: 角色是否允许切房(房主不允许)
    static func decide(translationY: CGFloat,
                       velocityY: CGFloat,
                       hasPrevious: Bool,
                       hasNext: Bool,
                       canSwipe: Bool = true) -> Direction {

        guard canSwipe else { return .none }

        // 快速轻扫:速度达标即可,不要求位移
        let isFling = abs(velocityY) >= velocityThreshold
        let isDrag = abs(translationY) >= translationThreshold

        guard isFling || isDrag else { return .none }

        // 以位移为主判方向,位移不足以速度补
        let upward = abs(translationY) >= 1 ? (translationY < 0) : (velocityY < 0)

        if upward {
            // 上滑 → 下一个房间
            return hasNext ? .next : .none
        } else {
            // 下滑 → 上一个房间
            return hasPrevious ? .previous : .none
        }
    }

    /// 根据判定结果算出目标下标。返回 nil 表示不动。
    static func targetIndex(current: Int,
                            direction: Direction,
                            total: Int) -> Int? {
        guard total > 0 else { return nil }

        switch direction {
        case .none:
            return nil
        case .previous:
            let target = current - 1
            return (target >= 0 && target < total) ? target : nil
        case .next:
            let target = current + 1
            return (target >= 0 && target < total) ? target : nil
        }
    }
}
