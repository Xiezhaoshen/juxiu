import UIKit

/// 海底探险主页面。
///
/// 只负责页面状态与交互；协议路径在 `RoomSeabedEndpoints.swift`，HTTP 在
/// `RoomSeabedService.swift`，轮次/下注/奖励等纯逻辑在 `RoomSeabedLogic.swift`，
/// 方便在没有 Xcode 的环境下用 `Tests/RoomSeabedTests.swift` 覆盖。
///
/// 入口：房间「更多」菜单。页面自己负责 IM 游戏群 `hzyy_game_seabed` 的
/// join/leave 与 `onSeabedMessage` 的绑定/清空。
final class SeabedGameViewController: BaseViewController {

    private enum StatusRequestMode {
        case initial
        case nextRound
    }

    private let roomId: String
    private var anchorUserId: String?

    // 服务端状态
    private var species: [SeabedSpecies] = []
    private var balance = 0
    private var dewdropRate = 0
    private var gameStatus: SeabedStatus?
    private var canBet = false
    private var gameOpen = false
    private var didLoadRateConfig = false

    // 轮次状态
    private var clock = SeabedRoundClock()
    private var currentBets: [String: Int] = [:]
    private var draft = SeabedBetDraft()
    private var step = 1
    private var roundGeneration = 0
    private var hasCompletedExplore = false

    // 请求/异步状态
    private var active = false
    private var isClosed = false
    private var isSubmitting = false
    private var isFetchingStatus = false
    private var isFetchingResult = false
    private var isResolvingAnchor = false
    private var isRequestingRule = false
    private var isPresentingResult = false
    private var statusRequestMode: StatusRequestMode = .initial
    private var statusRetryCount = 0

    // 开奖
    private var pendingRewardSignal: SeabedRewardSignal?
    private var pendingResultSummary: SeabedRewardSummary?
    private var hasShownResult = false

    // 公告
    private var announcements: [SeabedWinAnnouncement] = []
    private var noticeIndex = 0

    // 定时器
    private var countdownTimer: Timer?
    private var noticeTimer: Timer?
    private var statusRetryTimer: Timer?

    // 子视图
    let noticeContainer = UIView()
    let noticeLabel = UILabel()
    let scrollView = UIScrollView()
    let contentStack = UIStackView()
    let balanceLabel = UILabel()
    let countdownLabel = UILabel()
    let roundHintLabel = UILabel()
    let speciesStack = UIStackView()
    let stepControl = UISegmentedControl(items: ["1", "10", "100"])
    let totalLabel = UILabel()
    let submitButton = UIButton(type: .system)
    private var speciesRows: [String: SeabedSpeciesRowView] = [:]

    init(roomId: String, anchorUserId: String? = nil) {
        self.roomId = roomId
        self.anchorUserId = anchorUserId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        cleanup()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "海底探险"
        setupUI()

        guard AuthManager.shared.isLoggedIn else {
            configureLoginRequired()
            return
        }

        active = true
        bindSeabedIM()
        resolveAnchorIfNeeded()
        loadInitialData()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        presentPendingResultIfPossible()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isMovingFromParent
            || isBeingDismissed
            || navigationController?.isBeingDismissed == true {
            cleanup()
        }
    }

    // MARK: - 初始加载

    private func loadInitialData() {
        showLoading("加载海底探险")
        Task {
            do {
                let config = try await RoomSeabedService.fetchGameConfig()
                await MainActor.run {
                    guard self.active, !self.isClosed else { return }
                    self.applyConfig(config)
                }
            } catch {
                await MainActor.run {
                    guard self.active, !self.isClosed else { return }
                    self.showError(error)
                    self.roundHintLabel.text = "游戏配置加载失败"
                }
            }

            async let announcementsTask = RoomSeabedService.fetchWinAnnouncements()
            async let rateTask = RoomSeabedService.fetchDewdropRate()

            self.requestStatus(mode: .initial)

            let fetchedAnnouncements = await announcementsTask
            let fetchedRate = await rateTask

            await MainActor.run {
                guard self.active, !self.isClosed else { return }
                self.announcements = fetchedAnnouncements
                self.noticeIndex = 0
                self.updateAnnouncementLabel(animated: false)
                self.startNoticeTimerIfNeeded()

                if let fetchedRate, fetchedRate > 0 {
                    self.dewdropRate = fetchedRate
                }
                self.didLoadRateConfig = true
                self.hideLoading()
                self.tryShowRewardIfPossible()
            }
        }
    }

    private func applyConfig(_ config: SeabedGameConfig) {
        species = config.species
        balance = config.oceanDewNum

        var bets: [String: Int] = [:]
        for item in config.species where item.userBetDewNum > 0 {
            bets[item.id] = max(bets[item.id] ?? 0, item.userBetDewNum)
        }
        currentBets = bets

        rebuildSpeciesRows()
        updateBalanceLabel()
        updateSubmitUI()
        tryShowRewardIfPossible()
    }

    private func rebuildSpeciesRows() {
        speciesStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        speciesRows.removeAll()

        for item in species {
            let row = SeabedSpeciesRowView()
            row.onAdd = { [weak self] in self?.addBet(for: item.id) }
            row.onSubtract = { [weak self] in self?.subtractBet(for: item.id) }
            speciesStack.addArrangedSubview(row)
            speciesRows[item.id] = row
        }
        refreshSpeciesRows()
    }

    private func refreshSpeciesRows() {
        for item in species {
            guard let row = speciesRows[item.id] else { continue }
            row.configure(species: item,
                          currentBet: currentBets[item.id] ?? 0,
                          pending: draft.amount(for: item.id),
                          enabled: canInteract)
        }
    }

    // MARK: - IM

    private func bindSeabedIM() {
        IMService.shared.onSeabedMessage = { [weak self] cmd, payload in
            DispatchQueue.main.async {
                self?.handleSeabedSignal(cmd: cmd, payload: payload)
            }
        }
        IMService.shared.joinSeabedGroup()
    }

    private func cleanup() {
        guard !isClosed else { return }
        isClosed = true
        active = false
        countdownTimer?.invalidate()
        countdownTimer = nil
        noticeTimer?.invalidate()
        noticeTimer = nil
        statusRetryTimer?.invalidate()
        statusRetryTimer = nil
        IMService.shared.onSeabedMessage = nil
        IMService.shared.leaveSeabedGroup()
    }

    private func handleSeabedSignal(cmd: String, payload: [String: Any]) {
        guard active, !isClosed else { return }
        // 经核对 Android `RoomCustomMessage` / `IMUtils`，海底群真实存在的
        // 开奖信令只有 `sync_seabed_rewards`；不存在 `sync_play`。
        guard cmd == "sync_seabed_rewards" else { return }
        guard let signal = SeabedRewardSignal(JSONObject(payload)) else { return }
        acceptReward(signal)
    }

    // MARK: - 房间主播

    private func resolveAnchorIfNeeded() {
        guard anchorUserId == nil || anchorUserId?.isEmpty == true else { return }
        guard !isResolvingAnchor else { return }
        isResolvingAnchor = true
        let targetRoomId = roomId

        Task {
            var resolved: String?
            do {
                resolved = try await RoomSeabedService.resolveAnchorUserId(roomId: targetRoomId)
            } catch {
                resolved = nil
            }
            await MainActor.run {
                self.isResolvingAnchor = false
                if let resolved, !resolved.isEmpty {
                    self.anchorUserId = resolved
                }
            }
        }
    }

    // MARK: - 状态 / 轮次

    private func requestStatus(mode: StatusRequestMode) {
        statusRequestMode = mode
        guard active, !isClosed, !isFetchingStatus else { return }
        isFetchingStatus = true

        Task {
            do {
                let status = try await RoomSeabedService.fetchGameStatus()
                await MainActor.run {
                    self.isFetchingStatus = false
                    guard self.active, !self.isClosed else { return }
                    switch mode {
                    case .initial:
                        self.applyInitialStatus(status)
                    case .nextRound:
                        self.applyNextRoundStatus(status)
                    }
                }
            } catch {
                await MainActor.run {
                    self.isFetchingStatus = false
                    guard self.active, !self.isClosed else { return }
                    Log.warn("海底探险状态查询失败：\((error as? LocalizedError)?.errorDescription ?? "")")
                    self.scheduleStatusRetry()
                }
            }
        }
    }

    private func applyInitialStatus(_ status: SeabedStatus) {
        gameStatus = status
        gameOpen = status.isGameOpen
        statusRetryCount = 0

        guard status.isGameOpen else {
            clock.reset()
            canBet = false
            roundHintLabel.text = "海底探险暂未开放"
            refreshSpeciesRows()
            updateRoundUI()
            updateSubmitUI()
            return
        }

        guard let initial = SeabedRoundClock.initial(countdown: status.countdownTime) else {
            roundHintLabel.text = "正在等待下一轮…"
            updateRoundUI()
            updateSubmitUI()
            scheduleStatusRetry()
            return
        }

        switch initial.phase {
        case .betting:
            beginBetting(seconds: initial.seconds,
                         allowBet: status.allowsBet,
                         isNewRound: false)
        case .exploring:
            beginExploring(seconds: initial.seconds)
        case .idle:
            scheduleStatusRetry()
        }
    }

    private func applyNextRoundStatus(_ status: SeabedStatus) {
        gameStatus = status
        gameOpen = status.isGameOpen

        guard status.isGameOpen else {
            clock.reset()
            canBet = false
            roundHintLabel.text = "海底探险暂未开放"
            refreshSpeciesRows()
            updateRoundUI()
            updateSubmitUI()
            return
        }

        guard status.countdownTime > SeabedRoundClock.exploreSeconds else {
            roundHintLabel.text = "正在等待下一轮…"
            updateRoundUI()
            updateSubmitUI()
            scheduleStatusRetry()
            return
        }

        statusRetryCount = 0
        let seconds = min(status.countdownTime - SeabedRoundClock.exploreSeconds,
                          SeabedRoundClock.betSeconds)
        beginBetting(seconds: seconds,
                     allowBet: status.allowsBet,
                     isNewRound: true)
    }

    private func scheduleStatusRetry() {
        statusRetryTimer?.invalidate()
        statusRetryTimer = nil
        guard active, !isClosed else { return }
        guard statusRetryCount < 8 else {
            roundHintLabel.text = "轮次同步失败，请退出后重新进入"
            return
        }
        statusRetryCount += 1

        let timer = Timer(timeInterval: 0.8, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.statusRetryTimer = nil
            self.requestStatus(mode: self.statusRequestMode)
        }
        RunLoop.main.add(timer, forMode: .common)
        statusRetryTimer = timer
    }

    private func beginBetting(seconds: Int, allowBet: Bool, isNewRound: Bool) {
        statusRetryTimer?.invalidate()
        statusRetryTimer = nil
        statusRetryCount = 0

        roundGeneration += 1
        clock.enterBetting(seconds: seconds)
        canBet = allowBet
        gameOpen = gameStatus?.isGameOpen ?? true

        draft.clear()
        hasShownResult = false
        hasCompletedExplore = false
        pendingRewardSignal = nil
        // 注意：不要丢弃 pendingResultSummary。页面可能正被兑换/记录页盖住，
        // 等回到本页时 viewDidAppear / 每秒 tick 会补弹开奖结果。
        if isNewRound {
            currentBets.removeAll()
        }

        roundHintLabel.text = "下注阶段：选择海洋生物和露珠数量"
        refreshSpeciesRows()
        updateRoundUI()
        updateSubmitUI()
        startCountdownTimer()
    }

    private func beginExploring(seconds: Int) {
        statusRetryTimer?.invalidate()
        statusRetryTimer = nil

        clock.enterExploring(seconds: seconds)
        canBet = false
        roundHintLabel.text = "探险阶段：等待本轮开奖"
        refreshSpeciesRows()
        updateRoundUI()
        updateSubmitUI()
        startCountdownTimer()
        tryShowRewardIfPossible()
    }

    private func startCountdownTimer() {
        countdownTimer?.invalidate()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.handleTick()
        }
        RunLoop.main.add(timer, forMode: .common)
        countdownTimer = timer
    }

    private func handleTick() {
        guard active, !isClosed else { return }
        let event = clock.tick()
        updateRoundUI()

        switch event {
        case .enteredExploring:
            canBet = false
            roundHintLabel.text = "探险阶段：等待本轮开奖"
            refreshSpeciesRows()
            updateSubmitUI()
            tryShowRewardIfPossible()

        case .exploreFinished:
            canBet = false
            hasCompletedExplore = true
            roundHintLabel.text = "本轮结束，等待下一轮…"
            countdownTimer?.invalidate()
            countdownTimer = nil
            refreshSpeciesRows()
            updateSubmitUI()
            pollResultFromStatusIfNeeded()
            requestStatus(mode: .nextRound)

        case .idle, .ticking:
            break
        }

        if clock.phase == .exploring, clock.remaining <= 2 {
            pollResultFromStatusIfNeeded()
        }
        // 上一次因为兑换/记录页或其它弹窗挡住而没弹出来的结果，这里补一次。
        presentPendingResultIfPossible()
    }

    func updateRoundUI() {
        countdownLabel.text = clock.countdownText
    }

    func updateBalanceLabel() {
        balanceLabel.text = "海洋露珠：\(max(0, balance))"
    }

    func updateSubmitUI() {
        let total = draft.total
        totalLabel.text = "本次合计：\(total) 露珠"
        totalLabel.textColor = total > balance ? Theme.Color.live : Theme.Color.gold

        let enabled = !isSubmitting && clock.phase == .betting && canBet && gameOpen && total > 0
        submitButton.isEnabled = enabled
        submitButton.setTitle(isSubmitting ? "下注中…" : "确认下注", for: .normal)
        submitButton.backgroundColor = enabled || isSubmitting ? Theme.Color.brand : Theme.Color.surfaceElevated
        submitButton.setTitleColor(.white, for: .normal)
        submitButton.setTitleColor(Theme.Color.textTertiary, for: .disabled)
        submitButton.alpha = (enabled || isSubmitting) ? 1 : 0.75
    }

    private var canInteract: Bool {
        active && !isClosed && clock.phase == .betting && canBet && gameOpen && !isSubmitting
    }

    // MARK: - 下注

    private func addBet(for seabedId: String) {
        guard canInteract else {
            showToast("当前不可下注")
            return
        }
        draft.add(seabedId: seabedId, step: step)
        refreshSpeciesRows()
        updateSubmitUI()
    }

    private func subtractBet(for seabedId: String) {
        guard canInteract else { return }
        draft.subtract(seabedId: seabedId, step: step)
        refreshSpeciesRows()
        updateSubmitUI()
    }

    @objc func stepChanged() {
        let options = [1, 10, 100]
        guard options.indices.contains(stepControl.selectedSegmentIndex) else { return }
        step = options[stepControl.selectedSegmentIndex]
    }

    @objc func submitTapped() {
        guard !isSubmitting else { return }
        let orderedIds = species.map(\.id)
        let items = draft.items(orderedIds: orderedIds)

        let validation = SeabedBetValidator.validate(
            draft: draft,
            phase: clock.phase,
            canBet: canBet,
            isGameOpen: gameOpen,
            availableDew: balance
        )

        switch validation {
        case .empty:
            showToast("请选择海洋生物并输入露珠数量")
            return
        case .unavailable:
            showToast("暂不能下注")
            return
        case .exceedsBalance(let available):
            showInsufficientDew(available: available)
            return
        case .ok:
            break
        }

        guard !items.isEmpty else {
            showToast("请选择海洋生物")
            return
        }

        let generation = roundGeneration
        isSubmitting = true
        refreshSpeciesRows()
        updateSubmitUI()

        Task {
            do {
                let result = try await RoomSeabedService.batchBet(roomId: roomId, items: items)
                await MainActor.run {
                    self.isSubmitting = false
                    guard self.active, !self.isClosed else { return }

                    guard result.success else {
                        self.refreshSpeciesRows()
                        self.updateSubmitUI()
                        self.showToast(result.message.isEmpty ? "下注失败" : result.message)
                        return
                    }

                    if let remaining = result.remainingDewNum {
                        self.balance = max(0, remaining)
                        self.updateBalanceLabel()
                    }

                    if generation == self.roundGeneration, !self.hasShownResult {
                        self.applyBetSuccess(result: result, submittedItems: items)
                        self.draft.clear()
                    }

                    self.refreshSpeciesRows()
                    self.updateSubmitUI()
                    let message = result.message.isEmpty ? "下注成功" : result.message
                    self.showToast(message)
                }
            } catch {
                await MainActor.run {
                    self.isSubmitting = false
                    guard self.active, !self.isClosed else { return }
                    self.refreshSpeciesRows()
                    self.updateSubmitUI()
                    if self.isDewInsufficient(error) {
                        self.showInsufficientDew(available: self.balance)
                    } else {
                        self.showError(error)
                    }
                }
            }
        }
    }

    private func applyBetSuccess(result: SeabedBatchBetResult,
                                 submittedItems: [SeabedBetItem]) {
        var recordByID: [String: Int] = [:]
        for record in result.betRecordList where !record.seabedId.isEmpty {
            // batchBet 是追加语义，响应里的 dewNum 已经是本轮累计值。
            recordByID[record.seabedId] = max(0, record.dewNum)
        }

        for item in submittedItems {
            if let absolute = recordByID[item.seabedId] {
                currentBets[item.seabedId] = absolute
            } else {
                currentBets[item.seabedId] = (currentBets[item.seabedId] ?? 0) + item.dewNum
            }
        }
    }

    private func isDewInsufficient(_ error: Error) -> Bool {
        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        return message.contains("露珠") && (message.contains("不足") || message.contains("不够"))
    }

    private func showInsufficientDew(available: Int) {
        let alert = UIAlertController(
            title: "露珠不足",
            message: "当前可用 \(max(0, available)) 露珠，是否前往兑换？",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "去兑换", style: .default) { [weak self] _ in
            self?.exchangeTapped()
        })
        present(alert, animated: true)
    }

    // MARK: - 开奖

    private func acceptReward(_ signal: SeabedRewardSignal) {
        guard active, !isClosed, !hasShownResult else { return }
        if signal.dewdropToDiamond > 0 {
            dewdropRate = signal.dewdropToDiamond
        }

        switch clock.phase {
        case .betting:
            // 下注段收到的 sync 多为上一轮迟包，不能污染本轮。
            return
        case .exploring:
            pendingRewardSignal = signal
            tryShowRewardIfPossible()
        case .idle:
            pendingRewardSignal = signal
            // 刚打开页面、status 还没回来时先存着；等进入探险段再展示。
            if hasCompletedExplore {
                tryShowRewardIfPossible()
            }
        }
    }

    private func tryShowRewardIfPossible() {
        guard active, !isClosed, !hasShownResult else { return }
        guard let signal = pendingRewardSignal else { return }
        guard clock.phase == .exploring || (clock.phase == .idle && hasCompletedExplore) else { return }

        let hasRate = signal.dewdropToDiamond > 0 || dewdropRate > 0
        guard hasRate || didLoadRateConfig else { return }

        guard !species.isEmpty else { return }

        let winner = species.first { $0.id == signal.seabedId }
        var winnerName = "中奖海洋生物"
        var winnerImage: String?
        var multiple = 1

        if let winner {
            winnerName = winner.name
            winnerImage = winner.imageURL
            multiple = max(1, winner.multiple)
        } else if let status = gameStatus, status.seabedId == signal.seabedId {
            winnerName = status.seabedName ?? winnerName
            winnerImage = status.seabedImage
            multiple = 1
        }

        let rate = signal.dewdropToDiamond > 0 ? signal.dewdropToDiamond : dewdropRate
        let ownBet = currentBets[signal.seabedId] ?? 0
        let summary = SeabedRewardSummary(
            winnerId: signal.seabedId,
            winnerName: winnerName,
            winnerImageURL: winnerImage,
            multiple: multiple,
            ownBetDewNum: ownBet,
            dewdropToDiamond: max(0, rate)
        )

        hasShownResult = true
        pendingRewardSignal = nil
        pendingResultSummary = summary
        currentBets.removeAll()
        refreshSpeciesRows()
        updateSubmitUI()
        presentPendingResultIfPossible()
    }

    private func pollResultFromStatusIfNeeded() {
        guard active, !isClosed, !hasShownResult, pendingRewardSignal == nil, !isFetchingResult else { return }
        guard clock.phase == .exploring || (clock.phase == .idle && hasCompletedExplore) else { return }
        isFetchingResult = true

        Task {
            var fetched: SeabedStatus?
            do {
                fetched = try await RoomSeabedService.fetchGameStatus()
            } catch {
                fetched = nil
            }
            await MainActor.run {
                self.isFetchingResult = false
                guard self.active, !self.isClosed, !self.hasShownResult else { return }
                guard self.clock.phase == .exploring || (self.clock.phase == .idle && self.hasCompletedExplore) else { return }
                guard let winnerId = fetched?.seabedId, !winnerId.isEmpty else { return }
                let signal = SeabedRewardSignal(
                    seabedId: winnerId,
                    secondNum: 0,
                    dewdropToDiamond: max(0, self.dewdropRate)
                )
                self.acceptReward(signal)
            }
        }
    }

    private func presentPendingResultIfPossible() {
        guard let summary = pendingResultSummary, !isPresentingResult else { return }
        guard viewIfLoaded?.window != nil, presentedViewController == nil else { return }
        pendingResultSummary = nil
        isPresentingResult = true
        let controller = SeabedResultViewController(summary: summary)
        present(controller, animated: true) { [weak self] in
            self?.isPresentingResult = false
        }
    }

    // MARK: - 公告

    private func updateAnnouncementLabel(animated: Bool) {
        let text: String
        if announcements.isEmpty {
            text = "公告：暂无中奖公告"
        } else {
            let item = announcements[noticeIndex % announcements.count]
            text = "公告：" + SeabedFormatter.announcementText(item)
        }

        if animated {
            UIView.transition(with: noticeLabel,
                              duration: 0.25,
                              options: .transitionCrossDissolve,
                              animations: { self.noticeLabel.text = text },
                              completion: nil)
        } else {
            noticeLabel.text = text
        }
    }

    private func startNoticeTimerIfNeeded() {
        noticeTimer?.invalidate()
        noticeTimer = nil
        guard active, !isClosed, announcements.count > 1 else { return }

        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.noticeIndex = (self.noticeIndex + 1) % max(1, self.announcements.count)
            self.updateAnnouncementLabel(animated: true)
        }
        RunLoop.main.add(timer, forMode: .common)
        noticeTimer = timer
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

    @objc func ruleTapped() {
        guard !isRequestingRule else { return }
        isRequestingRule = true
        showLoading("加载规则")
        Task {
            do {
                let value = try await RoomSeabedService.fetchRuleValue()
                await MainActor.run {
                    self.isRequestingRule = false
                    self.hideLoading()
                    guard self.active, !self.isClosed else { return }
                    guard let value,
                          !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        self.showToast("暂无活动规则")
                        return
                    }
                    self.push(SeabedRuleViewController(content: value))
                }
            } catch {
                await MainActor.run {
                    self.isRequestingRule = false
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    @objc func exchangeTapped() {
        let controller = SeabedExchangeViewController(
            roomId: roomId,
            anchorUserId: anchorUserId
        ) { [weak self] response in
            guard let self else { return }
            self.balance = response.availableDewNum
            self.updateBalanceLabel()
            self.updateSubmitUI()
            self.showToast("赠送成功，获得 \(response.dewNum) 露珠")
        }
        push(controller)
    }

    @objc func consumeRecordsTapped() {
        push(SeabedRecordsViewController(kind: .consume))
    }

    @objc func exploreRecordsTapped() {
        push(SeabedRecordsViewController(kind: .explore))
    }
}
