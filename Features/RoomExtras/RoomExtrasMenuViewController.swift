import UIKit

/// 房间「更多」入口面板。
///
/// 这是 iOS 目前没有的 RoomMorePop 等价物：只列**本轮新增、后端已确认存在**的能力。
/// 已由 `RoomViewController` 内置的心愿单 / 红包 / 送礼记录 / 麦位 / PK / 管理员
/// 不在这里重复。
final class RoomExtrasMenuViewController: BaseViewController {

    private let roomId: String
    private let isHost: Bool
    private let isAdmin: Bool
    private let currentBackdropId: String?
    private let currentDetail: JSONObject

    /// 背景设置成功后回调给房间，方便接线者把背景图应用到视频容器。
    /// 不接也不影响接口调用，但背景变化不会即时反映到已打开的房间画面上。
    var onBackdropApplied: ((RoomBackdrop) -> Void)?
    /// 一键清屏成功后回调给房间，用于清空本地公屏。
    var onClearScreen: (() -> Void)?
    /// 点选常用语后回调给房间，由房间发公屏。
    var onSendStockWord: ((String) -> Void)?

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private var sections: [UIView] = []
    private var showsGameEntry = true

    init(roomId: String,
         isHost: Bool,
         isAdmin: Bool,
         currentBackdropId: String?,
         currentDetail: JSONObject) {
        self.roomId = roomId
        self.isHost = isHost
        self.isAdmin = isAdmin
        self.currentBackdropId = currentBackdropId
        self.currentDetail = currentDetail
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "房间更多"
        setupLayout()
        rebuildSections()
        Task {
            if let show = try? await UserExtendService.isShowGame() {
                await MainActor.run {
                    self.showsGameEntry = show
                    self.rebuildSections()
                }
            }
        }
    }

    private var isManager: Bool { isHost || isAdmin }

    private func setupLayout() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor,
                                                  constant: Theme.Metric.horizontalInset),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor,
                                                   constant: -Theme.Metric.horizontalInset)
        ])
    }

    private func rebuildSections() {
        sections.forEach { $0.removeFromSuperview() }
        sections.removeAll()

        var roomItems: [MenuListView.Item] = []
        var roomHandlers: [() -> Void] = []

        roomItems.append(.init(title: "房间背景", value: isHost ? nil : "仅主播可设置"))
        roomHandlers.append { [weak self] in self?.openBackdrop() }

        if isHost {
            roomItems.append(.init(title: "房间设置"))
            roomHandlers.append { [weak self] in self?.openRoomSettings() }

            roomItems.append(.init(title: "更换房型 / 转 KTV"))
            roomHandlers.append { [weak self] in self?.openRoomType() }

            roomItems.append(.init(title: "清除全麦魅力值", showsChevron: false))
            roomHandlers.append { [weak self] in self?.confirmClearGiftNum() }

            roomItems.append(.init(title: "房间流水"))
            roomHandlers.append { [weak self] in self?.openRoomWater() }

            roomItems.append(.init(title: "房间详情"))
            roomHandlers.append { [weak self] in self?.openRoomRecordDetails() }
        }

        if isManager {
            roomItems.append(.init(title: "管理员"))
            roomHandlers.append { [weak self] in self?.openEmcees() }

            roomItems.append(.init(title: "禁言用户"))
            roomHandlers.append { [weak self] in self?.openBannedUsers() }

            roomItems.append(.init(title: "麦位管理"))
            roomHandlers.append { [weak self] in self?.openSeatAdmin() }

            roomItems.append(.init(title: "房间拉黑"))
            roomHandlers.append { [weak self] in self?.openShieldingList() }

            roomItems.append(.init(title: "发送弹幕", showsChevron: false))
            roomHandlers.append { [weak self] in self?.promptTrumpet() }

            roomItems.append(.init(title: "清除用户礼物值", showsChevron: false))
            roomHandlers.append { [weak self] in self?.chooseUserToClearGift() }
        }

        if isManager {
            roomItems.append(.init(title: "一键清屏", showsChevron: false))
            roomHandlers.append { [weak self] in self?.confirmClearScreen() }
        }

        if !roomItems.isEmpty {
            addSection(title: "房间设置", items: roomItems, handlers: roomHandlers)
        }

        var contentItems: [MenuListView.Item] = []
        var contentHandlers: [() -> Void] = []

        contentItems.append(.init(title: "常用语"))
        contentHandlers.append { [weak self] in self?.openStockWords() }

        contentItems.append(.init(title: "房间音乐 / 播放列表"))
        contentHandlers.append { [weak self] in self?.openMusic() }

        contentItems.append(.init(title: "KTV 点歌 / 切歌"))
        contentHandlers.append { [weak self] in self?.openKTV() }

        contentItems.append(.init(title: "我的节目单 / 歌单"))
        contentHandlers.append { [weak self] in self?.openPrograms() }

        contentItems.append(.init(title: "竞拍 / 拍拍"))
        contentHandlers.append { [weak self] in self?.openAuction() }

        if isManager {
            contentItems.append(.init(title: "牵手 / 良缘关系"))
            contentHandlers.append { [weak self] in self?.openHeartRelations() }

            contentItems.append(.init(title: "心动连线"))
            contentHandlers.append { [weak self] in self?.openHeartConnect() }

            contentItems.append(.init(title: "热度卡"))
            contentHandlers.append { [weak self] in self?.openHotCards() }

            contentItems.append(.init(title: "福袋礼物"))
            contentHandlers.append { [weak self] in self?.openLuckyBoxes() }

            contentItems.append(.init(title: "已结束歌单"))
            contentHandlers.append { [weak self] in self?.openFinishedSongs() }
        }

        contentItems.append(.init(title: "福利活动"))
        contentHandlers.append { [weak self] in self?.openGiftEvent() }

        contentItems.append(.init(title: "分享房间"))
        contentHandlers.append { [weak self] in self?.openShareRoom() }

        contentItems.append(.init(title: "房间榜单"))
        contentHandlers.append { [weak self] in self?.openRanking() }

        if isHost {
            contentItems.append(.init(title: "PK 邀请 / 管理"))
            contentHandlers.append { [weak self] in self?.openPK() }
        }

        contentItems.append(.init(title: "海底探险"))
        contentHandlers.append { [weak self] in self?.openSeabed() }

        if showsGameEntry {
            contentItems.append(.init(title: "游戏"))
            contentHandlers.append { [weak self] in self?.openGames() }

            contentItems.append(.init(title: "大转盘"))
            contentHandlers.append { [weak self] in self?.openTurnplate() }
        }

        if !contentItems.isEmpty {
            addSection(title: "房间内容", items: contentItems, handlers: contentHandlers)
        }

        if !AuthManager.shared.isLoggedIn {
            let hint = UILabel()
            hint.text = "当前未登录，进入功能页后接口会提示登录。"
            hint.font = Theme.Font.caption
            hint.textColor = Theme.Color.textTertiary
            hint.numberOfLines = 0
            contentStack.addArrangedSubview(hint)
            sections.append(hint)
        }
    }

    private func addSection(title: String,
                            items: [MenuListView.Item],
                            handlers: [() -> Void]) {
        let header = UILabel()
        header.text = title
        header.font = Theme.Font.caption
        header.textColor = Theme.Color.textTertiary
        contentStack.addArrangedSubview(header)
        sections.append(header)

        let list = MenuListView(items: items)
        list.onSelect = { index in
            guard handlers.indices.contains(index) else { return }
            handlers[index]()
        }
        contentStack.addArrangedSubview(list)
        sections.append(list)
    }

    // MARK: - 跳转

    private func push(_ controller: UIViewController) {
        if let navigationController {
            navigationController.pushViewController(controller, animated: true)
        } else {
            let nav = UINavigationController(rootViewController: controller)
            present(nav, animated: true)
        }
    }

    private func openBackdrop() {
        let controller = RoomBackdropViewController(roomId: roomId,
                                                    currentBackdropId: currentBackdropId,
                                                    isHost: isHost)
        controller.onApplied = { [weak self] backdrop in
            self?.onBackdropApplied?(backdrop)
        }
        push(controller)
    }

    private func openRoomType() {
        let controller = RoomChangeTypeViewController(roomId: roomId, isHost: isHost)
        push(controller)
    }

    private func openRoomSettings() {
        push(RoomSettingsViewController(roomId: roomId, current: currentDetail))
    }

    private func openEmcees() {
        push(RoomEmceeViewController(roomId: roomId))
    }

    private func openBannedUsers() {
        push(RoomBannedListViewController(roomId: roomId))
    }

    private func openSeatAdmin() {
        push(RoomSeatAdminViewController(roomId: roomId))
    }

    private func openShieldingList() {
        push(RoomShieldingListViewController(roomId: roomId))
    }

    private func openRoomWater() {
        push(RoomWaterViewController(roomId: roomId))
    }

    private func promptTrumpet() {
        let alert = UIAlertController(title: "发送弹幕",
                                      message: "弹幕内容会发送到当前房间",
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "输入弹幕内容"
            field.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "发送", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let text = (alert?.textFields?.first?.text ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                self.showToast("弹幕内容不能为空")
                return
            }
            self.showLoading("发送中")
            Task {
                do {
                    try await RoomManageService.sendTrumpet(roomId: self.roomId, data: text)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("弹幕已发送")
                    }
                } catch {
                    await MainActor.run {
                        self.hideLoading()
                        self.showError(error)
                    }
                }
            }
        })
        present(alert, animated: true)
    }

    private func chooseUserToClearGift() {
        showLoading("读取观众")
        Task {
            do {
                let viewers = try await RoomManageService.fetchViewers(roomId: roomId)
                await MainActor.run {
                    self.hideLoading()
                    let candidates = viewers.filter { !$0.userId.isEmpty }
                    guard !candidates.isEmpty else {
                        self.showToast("当前没有可操作的观众")
                        return
                    }
                    let alert = UIAlertController(title: "清除用户礼物值",
                                                  message: nil,
                                                  preferredStyle: .actionSheet)
                    for viewer in candidates {
                        alert.addAction(UIAlertAction(title: viewer.nickname, style: .default) { [weak self] _ in
                            self?.clearGift(for: viewer)
                        })
                    }
                    alert.addAction(UIAlertAction(title: "取消", style: .cancel))
                    if let popover = alert.popoverPresentationController {
                        popover.sourceView = self.view
                        popover.sourceRect = CGRect(x: self.view.bounds.midX,
                                                    y: self.view.bounds.midY,
                                                    width: 1,
                                                    height: 1)
                        popover.permittedArrowDirections = []
                    }
                    self.present(alert, animated: true)
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func clearGift(for viewer: RoomViewer) {
        showLoading("处理中")
        Task {
            do {
                try await RoomManageService.clearUserGiftNum(roomId: roomId, userId: viewer.userId)
                await MainActor.run {
                    self.hideLoading()
                    self.showToast("已清除「\(viewer.nickname)」的礼物值")
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func openStockWords() {
        let controller = RoomStockWordsViewController()
        controller.onSendWord = { [weak self] word in
            self?.onSendStockWord?(word)
            self?.dismiss(animated: true)
        }
        push(controller)
    }

    private func openMusic() {
        push(RoomMusicViewController(roomId: roomId))
    }

    private func openKTV() {
        push(RoomKTVViewController(roomId: roomId, canManageSongs: isManager))
    }

    private func openPrograms() {
        push(RoomProgramViewController())
    }

    private func openAuction() {
        push(RoomAuctionViewController(roomId: roomId, isHost: isHost, isAdmin: isAdmin))
    }

    private func openHeartRelations() {
        push(RoomHeartRelationViewController())
    }

    private func openHeartConnect() {
        push(RoomHeartConnectViewController(roomId: roomId))
    }

    private func openPK() {
        push(RoomPKViewController(roomId: roomId))
    }

    private func openHotCards() {
        push(RoomHotCardViewController(roomId: roomId))
    }

    private func openLuckyBoxes() {
        let recipient = currentDetail.string("userId", "anchorUserId") ?? ""
        push(RoomLuckyBoxViewController(roomId: roomId, recipientId: recipient))
    }

    private func openFinishedSongs() {
        push(RoomFinishedSongsViewController(roomId: roomId))
    }

    private func openRoomRecordDetails() {
        push(RoomRecordDetailsViewController(roomId: roomId))
    }

    private func openGames() {
        push(RoomGameListViewController(roomId: roomId))
    }

    private func openTurnplate() {
        push(RoomTurnplateViewController(roomId: roomId))
    }

    private func openGiftEvent() {
        push(GiftEventViewController())
    }

    private func openShareRoom() {
        let title = currentDetail.string("title", "roomTitle") ?? "直播间"
        push(RoomShareViewController(roomId: roomId, roomTitle: title))
    }

    private func openRanking() {
        push(RankingViewController())
    }

    private func openSeabed() {
        push(SeabedGameViewController(roomId: roomId))
    }

    // MARK: - 清屏

    private func confirmClearScreen() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let alert = UIAlertController(title: "一键清屏",
                                      message: "清空本房间的公屏内容？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "清屏", style: .destructive) { [weak self] _ in
            self?.clearScreen()
        })
        present(alert, animated: true)
    }

    private func clearScreen() {
        showLoading("清屏中")
        Task {
            do {
                try await RoomExtrasService.clearScreen(roomId: roomId)
                await MainActor.run {
                    self.hideLoading()
                    self.onClearScreen?()
                    self.showToast("已清屏")
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    // MARK: - 清除全麦魅力值

    private func confirmClearGiftNum() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let alert = UIAlertController(title: "清除全麦魅力值",
                                      message: "将清除全麦礼物值（后端 clearAllGiftNum），此操作不可恢复，确认？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "清除", style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.showLoading("清除中")
            Task {
                do {
                    try await RoomExtrasService.clearAllGiftNum(roomId: self.roomId)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("已清除全麦礼物值")
                    }
                } catch {
                    await MainActor.run {
                        self.hideLoading()
                        self.showError(error)
                    }
                }
            }
        })
        present(alert, animated: true)
    }
}
