import UIKit

/// 麦位协调器。
///
/// 从 827 行的 `RoomViewController` 里抽出来的第一块(约 220 行),
/// 承担麦位相关的**全部**职责:网格构建、上麦申请状态机、封麦/禁言/踢人、审批面板。
///
/// 为什么要拆:迁过来之前,这个 VC 同时管进房、拉流、公屏、礼物、麦位、审批、PK 七件事,
/// 和 Android 的 `ChatRoomActivity`(1527 行)是同一个病。拆分后 VC 只做编排。
///
/// 边界约定:
/// - 本类**不碰** TRTC 与 IM,只调 `SeatService` 的 HTTP 接口
/// - 需要弹窗时通过 `host` 提供上下文,自己不持有 VC
/// - 提示与报错通过 `onToast` / `onError` 回抛,由 VC 统一展示(避免每个组件各弹一套)
final class RoomSeatCoordinator {

    let roomId: String

    private(set) var ability: RoomAbility
    private(set) var permissions: RoomPermissions
    private(set) var applyState: SeatApplyState = .idle
    private(set) var seatGrid: SeatGridView?

    /// 弹窗、Alert 的宿主
    weak var host: UIViewController?

    var onToast: ((String) -> Void)?
    var onError: ((Error) -> Void)?
    /// 需要打开用户卡片时回调(VC 负责展示)
    var onShowProfile: ((SeatModel) -> Void)?

    init(roomId: String,
         ability: RoomAbility,
         permissions: RoomPermissions,
         host: UIViewController?) {
        self.roomId = roomId
        self.ability = ability
        self.permissions = permissions
        self.host = host
    }

    // MARK: - 网格

    /// 需要挂麦位时返回网格,不需要时返回 nil(纯视频直播)。
    ///
    /// 布局由 VC 负责 —— 协调器不该知道网格放在屏幕的哪个位置。
    func makeGrid(seats: [SeatModel]) -> SeatGridView? {
        seatGrid?.removeFromSuperview()
        seatGrid = nil

        guard ability.seatCount > 0 else { return nil }

        let grid = SeatGridView(ability: ability, seats: seats)
        grid.onSeatTapped = { [weak self] seat in
            self?.handleTap(seat)
        }
        grid.onSeatLongPressed = { [weak self] seat in
            self?.showSeatManage(for: seat)
        }
        grid.refreshApplyState(applyState)

        seatGrid = grid
        return grid
    }

    func updateVolume(userId: String, volume: Int) {
        seatGrid?.updateVolume(userId: userId, volume: volume)
    }

    func apply(seats: [SeatModel]) {
        seatGrid?.apply(seats: seats)
    }

    // MARK: - 刷新

    /// 重新拉麦位。
    ///
    /// 麦位变化很频繁(每次上麦下麦都会触发),但只有十几个格子,
    /// 比「整个房间详情重拉」便宜得多。
    func refresh() {
        Task {
            do {
                let seats = try await SeatService.fetchSeats(roomId: roomId)
                await MainActor.run {
                    self.apply(seats: seats)
                }
            } catch {
                Log.warn("刷新麦位失败:\((error as? LocalizedError)?.errorDescription ?? "")")
            }
        }
    }

    // MARK: - 点击麦位

    func handleTap(_ seat: SeatModel) {
        if seat.isHost {
            onToast?("主播位")
            return
        }

        // 有人 → 看资料;空麦 → 走上麦流程
        guard seat.isEmpty else {
            if seat.isLocked {
                onToast?("该麦位已被锁定")
            } else {
                onShowProfile?(seat)
            }
            return
        }

        guard ability.hasMicUp else {
            onToast?("本房间不支持上麦")
            return
        }

        // 已经在麦上 → 点空麦视为下麦
        if case .onSeat = applyState {
            promptLeaveSeat()
            return
        }

        // 已申请、还在等审批 → 允许撤销。
        // 之前这里是「提示等待审批」,用户申请错了位就只能干等房主拒绝。
        if applyState == .applying {
            promptCancelApply()
            return
        }

        guard applyState.canApply else {
            onToast?(applyState.buttonTitle)
            return
        }

        applyUpWheat(seatIndex: seat.index)
    }

    // MARK: - 上麦

    /// 申请上麦。
    ///
    /// 状态机在这里起作用:`applying` 期间按钮不可再点,
    /// 否则用户连点会连发请求,房主的申请列表里出现重复条目 ——
    /// Android 靠 `applyUpWheatSuccess` 回调规避,但那时请求已经发出去了。
    private func applyUpWheat(seatIndex: Int) {
        setApplyState(.applying)

        Task {
            do {
                try await SeatService.applyUpWheat(roomId: roomId, seatIndex: seatIndex)
                await MainActor.run {
                    self.onToast?("已申请上麦,等待房主同意")
                }
            } catch {
                await MainActor.run {
                    self.setApplyState(.idle)
                    self.onError?(error)
                }
            }
        }
    }

    private func promptLeaveSeat() {
        let alert = UIAlertController(title: "下麦", message: "确定要下麦吗?", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "下麦", style: .destructive) { [weak self] _ in
            self?.leaveSeat()
        })
        host?.present(alert, animated: true)
    }

    private func leaveSeat() {
        Task {
            do {
                try await SeatService.leaveSeat(roomId: roomId)
                await MainActor.run {
                    self.setApplyState(.idle)
                }
            } catch {
                await MainActor.run { self.onError?(error) }
            }
        }
    }

    /// 撤销上麦申请。
    private func promptCancelApply() {
        let alert = UIAlertController(title: "撤销申请",
                                      message: "你的上麦申请还在等待房主同意,要撤销吗?",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "继续等待", style: .cancel))
        alert.addAction(UIAlertAction(title: "撤销申请", style: .destructive) { [weak self] _ in
            self?.cancelApply()
        })
        host?.present(alert, animated: true)
    }

    private func cancelApply() {
        Task {
            do {
                try await SeatService.cancelApply(roomId: roomId)
                await MainActor.run {
                    self.setApplyState(.idle)
                    self.onToast?("已撤销申请")
                }
            } catch {
                await MainActor.run { self.onError?(error) }
            }
        }
    }

    /// 被 IM 信令通知「你已上麦」时调用。
    func markOnSeat(index: Int) {
        setApplyState(.onSeat(index: index))
    }

    private func setApplyState(_ state: SeatApplyState) {
        applyState = state
        seatGrid?.refreshApplyState(state)
    }

    // MARK: - 麦位管理

    private func showSeatManage(for seat: SeatModel) {
        // 长按空麦只有在能封麦时才有意义
        if seat.isEmpty && !permissions.canLockSeat {
            return
        }
        // 观众长按空麦:没有可做的事
        if seat.isEmpty && permissions.seatActions == [.viewProfile] {
            return
        }

        let sheet = SeatManageSheet(seat: seat, actions: permissions.seatActions)
        sheet.onSelect = { [weak self] action in
            self?.handleAction(action, seat: seat)
        }
        if let hostView = host?.view {
            sheet.present(in: hostView)
        }
    }

    private func handleAction(_ action: SeatAction, seat: SeatModel) {
        guard let userId = seat.userId else {
            if action == .toggleLock {
                toggleLock(seat)
            }
            return
        }

        switch action {
        case .toggleLock:
            toggleLock(seat)

        case .toggleMute:
            setMuted(userId: userId, muted: !seat.isMuted)

        case .kick:
            confirmKick(seat: seat)

        case .toggleAdmin:
            toggleAdmin(seat)

        case .viewProfile:
            onShowProfile?(seat)
        }
    }

    /// 设为 / 取消房间管理员。`addEmcee(isEmcee:)` 同时负责两个方向。
    private func toggleAdmin(_ seat: SeatModel) {
        guard let userId = seat.userId, !userId.isEmpty else { return }
        guard !seat.isHost else {
            onToast?("主持人无需设为管理员")
            return
        }
        let target = seat.role != .admin
        Task {
            do {
                try await RoomManageService.setEmcee(roomId: roomId,
                                                     userId: userId,
                                                     isEmcee: target)
                await MainActor.run {
                    self.onToast?(target ? "已设为管理员" : "已取消管理员")
                    self.refresh()
                }
            } catch {
                await MainActor.run { self.onError?(error) }
            }
        }
    }

    private func toggleLock(_ seat: SeatModel) {
        let target = !seat.isLocked

        // 后端封麦/解封用的是麦位记录 ID(wheatId),不是麦位序号。
        guard !seat.wheatId.isEmpty else {
            onToast?("麦位数据缺少 ID,无法操作")
            return
        }

        Task {
            do {
                try await SeatService.setSeatLocked(wheatId: seat.wheatId, locked: target)
                await MainActor.run {
                    self.onToast?(target ? "已封麦" : "已解封")
                    self.refresh()
                }
            } catch {
                await MainActor.run { self.onError?(error) }
            }
        }
    }

    private func setMuted(userId: String, muted: Bool) {
        Task {
            do {
                try await SeatService.setUserMuted(roomId: roomId,
                                                   targetUserId: userId,
                                                   muted: muted)
                await MainActor.run {
                    self.onToast?(muted ? "已禁言" : "已解除禁言")
                    self.refresh()
                }
            } catch {
                await MainActor.run { self.onError?(error) }
            }
        }
    }

    private func confirmKick(seat: SeatModel) {
        let alert = UIAlertController(
            title: "踢下麦",
            message: "确定将 \(seat.nickname) 请下麦吗?",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "踢下麦", style: .destructive) { [weak self] _ in
            self?.kick(seat: seat)
        })
        host?.present(alert, animated: true)
    }

    private func kick(seat: SeatModel) {
        Task {
            do {
                // 踢出房间用专门的接口(`kickOutRoom`),不再复用「下麦」——
                // 复用会把「踢出」和「下麦」混为一谈,语义和权限都不同。
                try await SeatService.kickOut(roomId: roomId, userId: seat.userId ?? "")
                await MainActor.run {
                    self.onToast?("已踢出房间")
                    self.refresh()
                }
            } catch {
                await MainActor.run { self.onError?(error) }
            }
        }
    }

    // MARK: - 审批

    var canAuditApply: Bool { permissions.canAuditApply }

    func presentAuditSheet() {
        guard permissions.canAuditApply, let hostView = host?.view else { return }

        let sheet = ApplyAuditSheet(roomId: roomId)
        sheet.onAudit = { [weak self] applicant, approved in
            self?.onToast?(approved ? "已同意 \(applicant.nickname) 上麦" : "已拒绝 \(applicant.nickname)")
            self?.refresh()
        }
        sheet.present(in: hostView)
    }
}
