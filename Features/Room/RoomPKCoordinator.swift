import UIKit

/// PK 协调器。
///
/// 从 `RoomViewController` 抽出来的第二块。只做三件事:
/// 挂载宫格、按信令更新、退场清理。
///
/// 之所以值得单独一个类:`mountPK` / `syncScores` / `penalty` / `dismiss` 这条链
/// 会被 6 个不同信令触发,留在 VC 里会和麦位、礼物的分支混成一片。
///
/// **尚未完成的部分**(不在本类职责内,属于 `LiveService`):
/// 跨房接流要调 `TRTCCloud.connectOtherRoom(otherRoomId)` 把对方主播的流
/// 拉进 `grid.rightVideoView`。这块必须在真机上对着 SDK 调,留了 TODO。
final class RoomPKCoordinator {

    private(set) var grid: PKGridView?
    private(set) var scoreboard: PKScoreboard?

    /// 容器(通常是视频区)。grid 会填满它。
    private weak var container: UIView?

    func attach(to container: UIView) {
        self.container = container
    }

    var isActive: Bool { grid != nil }

    // MARK: - 挂载

    func mount(_ scoreboard: PKScoreboard) {
        guard let container else {
            Log.warn("PK 容器未设置,忽略挂载")
            return
        }

        self.scoreboard = scoreboard

        if grid == nil {
            let newGrid = PKGridView()
            newGrid.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(newGrid)
            NSLayoutConstraint.activate([
                newGrid.topAnchor.constraint(equalTo: container.topAnchor),
                newGrid.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                newGrid.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                newGrid.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ])
            grid = newGrid
        }

        grid?.render(scoreboard)
    }

    // MARK: - 更新

    func syncScores(left: Double?, right: Double?) {
        guard var current = scoreboard else { return }
        current.applyScores(left: left, right: right)
        scoreboard = current
        grid?.updateScores(left: left, right: right)
    }

    func setPenalty(_ on: Bool, reason: String?) {
        guard var current = scoreboard else { return }
        current.isPenaltyPhase = on
        current.penaltyReason = on ? reason : nil
        mount(current)
    }

    // MARK: - 清理

    func dismiss() {
        grid?.removeFromSuperview()
        grid = nil
        scoreboard = nil
    }
}
