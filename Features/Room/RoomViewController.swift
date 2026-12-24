import UIKit

/// 直播间(观众端)。
///
/// **本轮做过一次拆分**:这个类原本 827 行,承担进房、拉流、公屏、礼物、麦位、
/// 审批、管理、PK 八件事 —— 和 Android `ChatRoomActivity`(1527 行)是同一个病。
///
/// 现在职责收敛为「编排」:
/// - 生命周期与进出房
/// - TRTC / IM 的接线
/// - 把 UI 布局交给各视图,把业务判断交给协调器
///
/// 拆出去的两块:
/// - `RoomSeatCoordinator` —— 麦位、上麦状态机、封麦/禁言/踢人、审批
/// - `RoomPKCoordinator`   —— PK 宫格、计分同步、惩罚阶段
final class RoomViewController: BaseViewController {

    private let roomId: String
    private let anchorUserId: String?

    // MARK: - 视图

    private let videoContainer = UIView()
    private let roomBackdropView = UIImageView()
    private let closeButton = UIButton(type: .system)
    private let titleLabel = UILabel()
    private let onlineLabel = UILabel()
    private let auditButton = UIButton(type: .system)
    private let wishButton = UIButton(type: .system)
    private let redPacketButton = UIButton(type: .system)
    private let giftRecordButton = UIButton(type: .system)
    private let extrasButton = UIButton(type: .system)
    private let chatTableView = UITableView(frame: .zero, style: .plain)
    private let inputField = UITextField()
    private let giftButton = UIButton(type: .system)
    private let giftBanner = GiftBannerView()

    // MARK: - 状态

    private var detail: RoomDetail?
    private var isEnteredRoom = false

    private let comboQueue = GiftComboQueue()
    private var giftPanel: GiftPanelView?

    /// 麦位与 PK 的业务逻辑都在协调器里
    private var seatCoordinator: RoomSeatCoordinator?
    private let pkCoordinator = RoomPKCoordinator()

    /// 公屏消息(渲染在 VC 自己的 tableView 上)
    private var messages: [ChatMessage] = []

    /// 上下滑切房的上下文。由 `HomeViewController` 在 push 时注入;
    /// 深链进入的房间没有这个上下文,所以不可滑动切换。
    var swipeContext: (rooms: [RoomSummary], index: Int)?

    /// 是否允许滑动切房(房主不允许,对应 Android `userIdentity == 0` 的判断)
    private var canSwipeRoom = true

    /// 是否可以在公屏发言。被禁言时为 false,输入框会禁用。
    private var canSpeak = true

    /// 在线心跳定时器。
    ///
    /// 服务端用 Redis Set 维护在线列表,靠客户端每 60s 心跳续期(TTL 300s)。
    /// **不心跳 → 300 秒后观众从列表里消失**,表现是「在线人数越来越少」。
    private var heartbeatTimer: Timer?

    // MARK: - 生命周期

    init(roomId: String, anchorUserId: String?) {
        self.roomId = roomId
        self.anchorUserId = anchorUserId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        pkCoordinator.attach(to: videoContainer)
        bindServices()
        Task { await loadRoom() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            leaveRoom()
        }
    }

    // MARK: - UI

    private func setupUI() {
        view.backgroundColor = .black

        videoContainer.backgroundColor = UIColor(hex: 0x101014)
        videoContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(videoContainer)

        // 房间背景垫在 TRTC 画面/麦位网格下面;有背景图时显示。
        roomBackdropView.contentMode = .scaleAspectFill
        roomBackdropView.clipsToBounds = true
        roomBackdropView.isHidden = true
        roomBackdropView.translatesAutoresizingMaskIntoConstraints = false
        videoContainer.addSubview(roomBackdropView)
        NSLayoutConstraint.activate([
            roomBackdropView.topAnchor.constraint(equalTo: videoContainer.topAnchor),
            roomBackdropView.leadingAnchor.constraint(equalTo: videoContainer.leadingAnchor),
            roomBackdropView.trailingAnchor.constraint(equalTo: videoContainer.trailingAnchor),
            roomBackdropView.bottomAnchor.constraint(equalTo: videoContainer.bottomAnchor)
        ])

        closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        closeButton.tintColor = .white
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(closeButton)

        titleLabel.font = Theme.Font.title
        titleLabel.textColor = .white
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)

        onlineLabel.font = Theme.Font.number
        onlineLabel.textColor = UIColor.white.withAlphaComponent(0.8)
        onlineLabel.isUserInteractionEnabled = true
        onlineLabel.translatesAutoresizingMaskIntoConstraints = false
        onlineLabel.addGestureRecognizer(
            UITapGestureRecognizer(target: self, action: #selector(peopleTapped))
        )
        view.addSubview(onlineLabel)

        auditButton.setTitle("上麦申请", for: .normal)
        auditButton.titleLabel?.font = Theme.Font.caption
        auditButton.setTitleColor(.white, for: .normal)
        auditButton.backgroundColor = Theme.Color.brand.withAlphaComponent(0.85)
        auditButton.layer.cornerRadius = 12
        auditButton.isHidden = true
        auditButton.addTarget(self, action: #selector(auditButtonTapped), for: .touchUpInside)
        auditButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(auditButton)

        wishButton.setTitle("心愿单", for: .normal)
        wishButton.titleLabel?.font = Theme.Font.caption
        wishButton.setTitleColor(.white, for: .normal)
        wishButton.backgroundColor = UIColor(hex: 0x2E7D5B, alpha: 0.9)
        wishButton.layer.cornerRadius = 12
        wishButton.addTarget(self, action: #selector(wishButtonTapped), for: .touchUpInside)
        wishButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(wishButton)

        redPacketButton.setTitle("红包", for: .normal)
        redPacketButton.titleLabel?.font = Theme.Font.caption
        redPacketButton.setTitleColor(.white, for: .normal)
        redPacketButton.backgroundColor = UIColor(hex: 0xB4291E, alpha: 0.9)
        redPacketButton.layer.cornerRadius = 12
        redPacketButton.addTarget(self, action: #selector(redPacketButtonTapped), for: .touchUpInside)
        redPacketButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(redPacketButton)

        giftRecordButton.setTitle("记录", for: .normal)
        giftRecordButton.titleLabel?.font = Theme.Font.caption
        giftRecordButton.setTitleColor(.white, for: .normal)
        giftRecordButton.backgroundColor = UIColor(hex: 0x3A3F55, alpha: 0.9)
        giftRecordButton.layer.cornerRadius = 12
        giftRecordButton.addTarget(self, action: #selector(giftRecordButtonTapped), for: .touchUpInside)
        giftRecordButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(giftRecordButton)

        extrasButton.setTitle("更多", for: .normal)
        extrasButton.titleLabel?.font = Theme.Font.caption
        extrasButton.setTitleColor(.white, for: .normal)
        extrasButton.backgroundColor = UIColor(hex: 0x3A3F55, alpha: 0.9)
        extrasButton.layer.cornerRadius = 12
        extrasButton.addTarget(self, action: #selector(extrasButtonTapped), for: .touchUpInside)
        extrasButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(extrasButton)

        // 上下滑切房的手势挂在整个视图上(而不是只挂公屏),
        // 否则用户在视频区滑动时切不了房。`cancelsTouchesInView = false`
        // 保证不影响按钮点击与麦位点击。
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.cancelsTouchesInView = false
        view.addGestureRecognizer(pan)
        chatTableView.backgroundColor = .clear
        chatTableView.separatorStyle = .none
        chatTableView.allowsSelection = true
        chatTableView.dataSource = self
        chatTableView.delegate = self
        chatTableView.register(UITableViewCell.self, forCellReuseIdentifier: "chat")
        chatTableView.transform = CGAffineTransform(scaleX: 1, y: -1)
        chatTableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(chatTableView)

        giftBanner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(giftBanner)
        giftBanner.bind(to: comboQueue)

        inputField.attributedPlaceholder = NSAttributedString(
            string: "说点什么…",
            attributes: [.foregroundColor: UIColor.white.withAlphaComponent(0.5)]
        )
        inputField.textColor = .white
        inputField.font = Theme.Font.footnote
        inputField.backgroundColor = UIColor.white.withAlphaComponent(0.14)
        inputField.layer.cornerRadius = 16
        inputField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        inputField.leftViewMode = .always
        inputField.delegate = self
        inputField.returnKeyType = .send
        inputField.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(inputField)

        giftButton.setTitle("🎁", for: .normal)
        giftButton.titleLabel?.font = UIFont.systemFont(ofSize: 22)
        giftButton.backgroundColor = Theme.Color.brand
        giftButton.layer.cornerRadius = 20
        giftButton.addTarget(self, action: #selector(giftTapped), for: .touchUpInside)
        giftButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(giftButton)

        NSLayoutConstraint.activate([
            videoContainer.topAnchor.constraint(equalTo: view.topAnchor),
            videoContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            videoContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            videoContainer.bottomAnchor.constraint(equalTo: view.centerYAnchor, constant: 80),

            closeButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            closeButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),

            titleLabel.leadingAnchor.constraint(equalTo: closeButton.trailingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: onlineLabel.leadingAnchor, constant: -8),

            onlineLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            onlineLabel.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),

            auditButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            auditButton.topAnchor.constraint(equalTo: onlineLabel.bottomAnchor, constant: 6),
            auditButton.widthAnchor.constraint(equalToConstant: 64),
            auditButton.heightAnchor.constraint(equalToConstant: 24),

            wishButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            wishButton.topAnchor.constraint(equalTo: auditButton.bottomAnchor, constant: 6),
            wishButton.widthAnchor.constraint(equalToConstant: 64),
            wishButton.heightAnchor.constraint(equalToConstant: 24),

            redPacketButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            redPacketButton.topAnchor.constraint(equalTo: wishButton.bottomAnchor, constant: 6),
            redPacketButton.widthAnchor.constraint(equalToConstant: 64),
            redPacketButton.heightAnchor.constraint(equalToConstant: 24),

            giftRecordButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            giftRecordButton.topAnchor.constraint(equalTo: redPacketButton.bottomAnchor, constant: 6),
            giftRecordButton.widthAnchor.constraint(equalToConstant: 64),
            giftRecordButton.heightAnchor.constraint(equalToConstant: 24),

            extrasButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            extrasButton.topAnchor.constraint(equalTo: giftRecordButton.bottomAnchor, constant: 6),
            extrasButton.widthAnchor.constraint(equalToConstant: 64),
            extrasButton.heightAnchor.constraint(equalToConstant: 24),

            chatTableView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            chatTableView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -80),
            chatTableView.topAnchor.constraint(equalTo: giftBanner.bottomAnchor, constant: 8),
            chatTableView.bottomAnchor.constraint(equalTo: inputField.topAnchor, constant: -8),

            giftBanner.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            giftBanner.topAnchor.constraint(equalTo: videoContainer.bottomAnchor, constant: 8),
            giftBanner.widthAnchor.constraint(equalToConstant: 248),
            giftBanner.heightAnchor.constraint(equalToConstant: 160),

            giftButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            giftButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
            giftButton.widthAnchor.constraint(equalToConstant: 40),
            giftButton.heightAnchor.constraint(equalToConstant: 40),

            inputField.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            inputField.trailingAnchor.constraint(equalTo: giftButton.leadingAnchor, constant: -8),
            inputField.bottomAnchor.constraint(equalTo: giftButton.bottomAnchor),
            inputField.heightAnchor.constraint(equalToConstant: 36)
        ])
    }

    // MARK: - 进房

    private func loadRoom() async {
        showLoading("进入房间")

        let endpoint = Endpoint(
            path: API.Live.roomDetail,
            // 后端签名 `directDetail(directPassword, directSeedingId, ...)`,
            // 参数名是 `directSeedingId`,不是 `id`
            parameters: Endpoint.params(("directSeedingId", roomId), ("joinRoom", 1)),
            requiresAuth: AuthManager.shared.isLoggedIn
        )

        do {
            let raw = try await APIClient.shared.request(endpoint, as: JSONObject.self)
            await MainActor.run {
                hideLoading()
                apply(detail: RoomDetail(raw))
            }
        } catch {
            await MainActor.run {
                hideLoading()
                showError(error)
            }
        }
    }

    private func apply(detail: RoomDetail) {
        self.detail = detail
        titleLabel.text = detail.title.isEmpty ? "直播间 \(roomId)" : detail.title
        onlineLabel.text = "\(detail.onlineCount) 人在看"

        // 房间背景(后端 `directDetail` 会带 backdropImg)
        if let backdrop = detail.raw.string("backdropImg"),
           !backdrop.isEmpty,
           let url = URL(string: backdrop) {
            roomBackdropView.setImage(url: url)
            roomBackdropView.isHidden = false
        } else {
            roomBackdropView.isHidden = true
        }

        // 能力模型:房型只用来查默认值,真正驱动 UI 的是这组开关
        let overrides = detail.raw.object("ability", "roomAbility")?.raw
        let ability = RoomAbilityResolver.resolve(roomType: detail.roomType, serverOverrides: overrides)

        // 角色:0 房主 / 1 管理 / 其他观众
        let role = RoomRole(userIdentity: detail.userIdentity)
        let isOwnerByUser = (detail.userIdentity == nil)
            && (TokenStore.shared.userId != nil)
            && (TokenStore.shared.userId == detail.ownerUserId)
        let permissions = RoomPermissions(role: role,
                                          isRoomOwner: role == .host || isOwnerByUser)
        // 房间 BGM 只由房主端混音推送;观众只同步 UI,避免与 TRTC 远端流叠音。
        RoomMusicPlayback.shared.isRoomHost = permissions.isRoomOwner

        setupSeatCoordinator(ability: ability, permissions: permissions, detail: detail)
        canSwipeRoom = permissions.canSwipeSwitchRoom
        // 进房时按角色设一次发言权限;运行中由禁言/解禁信令更新
        canSpeak = !permissions.canSpeak      // 先取反,让 setCanSpeak 一定走赋值分支
        setCanSpeak(permissions.canSpeak)
        Log.liveLog("房间 \(roomId) roomType=\(detail.roomType) role=\(role) ability=\(ability)")

        // 主播 userId 优先取列表页带过来的,兜底用房间详情
        let candidate = (anchorUserId?.isEmpty == false) ? anchorUserId : detail.anchorUserId
        let anchor = candidate?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !anchor.isEmpty else {
            showToast("房间数据缺少主播 ID,无法拉流")
            enterIM()
            return
        }

        guard let sig = TokenStore.shared.imUserSig, !sig.isEmpty else {
            showToast("缺少 userSig,请先登录")
            return
        }

        LiveService.shared.enterRoom(roomId,
                                     userId: TokenStore.shared.userId ?? anchor,
                                     userSig: sig,
                                     role: permissions.isRoomOwner ? .anchor : .audience)
        isEnteredRoom = true

        // 房主自己开播:开本地摄像头预览 + 推本地音频。
        // 观众只需要等远端流,这里不做本地采集。
        if permissions.isRoomOwner {
            LiveService.shared.startLocalPreview(in: videoContainer)
            LiveService.shared.startLocalAudio()
        }
        startHeartbeat()
        enterIM()
    }

    // MARK: - 在线心跳

    /// 开始心跳。进房成功后调用。
    private func startHeartbeat() {
        stopHeartbeat()

        // 立刻发一次:服务端加入在线列表后才统计得到这个人
        sendHeartbeat()

        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            self?.sendHeartbeat()
        }
        RunLoop.main.add(timer, forMode: .common)
        heartbeatTimer = timer
    }

    private func stopHeartbeat() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
    }

    private func sendHeartbeat() {
        // 心跳失败不打扰用户 —— 那是「房间还在,只是统计不准」,
        // 弹 toast 反而更烦。失败只记日志。
        Task {
            do {
                try await APIClient.shared.requestVoid(
                    Endpoint(path: API.Live.heartbeat,
                             parameters: Endpoint.params(("directSeedingId", roomId)))
                )
            } catch {
                Log.warn("心跳失败:\((error as? LocalizedError)?.errorDescription ?? "")")
            }
        }
    }

    /// 装配麦位协调器并挂载网格。
    ///
    /// 布局留在 VC,业务留给协调器 —— 协调器不知道网格该放哪,VC 不关心上麦怎么走。
    private func setupSeatCoordinator(ability: RoomAbility,
                                      permissions: RoomPermissions,
                                      detail: RoomDetail) {
        seatCoordinator?.seatGrid?.removeFromSuperview()

        let coordinator = RoomSeatCoordinator(roomId: roomId,
                                              ability: ability,
                                              permissions: permissions,
                                              host: self)
        coordinator.onToast = { [weak self] message in self?.showToast(message) }
        coordinator.onError = { [weak self] error in self?.showError(error) }
        coordinator.onShowProfile = { [weak self] seat in
            self?.showUserCard(userId: seat.userId ?? "",
                               nickname: seat.nickname,
                               avatar: seat.avatar)
        }
        seatCoordinator = coordinator

        auditButton.isHidden = !coordinator.canAuditApply

        let seats = Self.seatModels(from: detail)
        guard let grid = coordinator.makeGrid(seats: seats) else {
            // 纯视频直播:不挂麦位
            videoContainer.isHidden = false
            return
        }

        grid.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(grid, aboveSubview: videoContainer)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: videoContainer.topAnchor, constant: 12),
            grid.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            grid.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            grid.bottomAnchor.constraint(equalTo: videoContainer.bottomAnchor, constant: -8)
        ])

        // 纯语音房没有视频画面,底色换成更中性的深灰
        if ability.isAudioOnly {
            videoContainer.backgroundColor = UIColor(hex: 0x121218)
        }
    }

    private static func seatModels(from detail: RoomDetail) -> [SeatModel] {
        (detail.raw.array("roomSeatList", "wheatList", "seats", "barleyList") ?? [])
            .map(SeatModel.init)
    }

    private func enterIM() {
        IMService.shared.joinRoom(roomId)
    }

    // MARK: - 服务接线

    private func bindServices() {
        LiveService.shared.onRemoteVideoAvailable = { [weak self] userId, available in
            guard let self, available else { return }
            // 房主自己就是本地预览,不对自己拉远端流。
            if userId == TokenStore.shared.userId { return }
            DispatchQueue.main.async {
                // PK 进行中:本房主播进左格,对方主播进右格。
                // 非 PK 状态一律进主画面容器。
                if self.pkCoordinator.isActive, let grid = self.pkCoordinator.grid {
                    let isLocalAnchor = (userId == self.detail?.anchorUserId)
                    let target = isLocalAnchor ? grid.leftVideoView : grid.rightVideoView
                    LiveService.shared.startRemoteView(userId: userId, in: target)
                } else {
                    LiveService.shared.startRemoteView(userId: userId, in: self.videoContainer)
                }
            }
        }

        LiveService.shared.onError = { [weak self] _, message in
            DispatchQueue.main.async { self?.showToast(message) }
        }

        LiveService.shared.onOtherRoomConnected = { [weak self] _, code, message in
            guard code != 0 else { return }
            DispatchQueue.main.async {
                self?.showToast("PK 连麦失败:\(message)")
            }
        }

        LiveService.shared.onVolumeChanged = { [weak self] userId, volume in
            DispatchQueue.main.async {
                self?.seatCoordinator?.updateVolume(userId: userId, volume: volume)
            }
        }

        IMService.shared.onRoomCustomMessage = { [weak self] _, sender, cmd, payload in
            guard let self else { return }
            self.handleSignal(cmd: cmd, sender: sender, payload: payload)
        }
    }

    /// 房间信令分发。
    ///
    /// 只做「翻译」:把 cmd 转成对应协调器的方法调用。
    /// 具体怎么做由协调器负责 —— 这个 switch 之前有 90 行,现在只剩分派。
    private func handleSignal(cmd: String, sender: String, payload: [String: Any]) {
        switch cmd {
        case IMService.Cmd.chatMessage.rawValue:
            let text = (payload["content"] as? String) ?? (payload["msg"] as? String) ?? ""
            guard !text.isEmpty else { return }
            let name = Self.payloadName(payload, fallback: sender)
            DispatchQueue.main.async {
                self.appendMessage(ChatMessage(sender: name,
                                               text: text,
                                               isSelf: sender == TokenStore.shared.userId))
            }

        case IMService.Cmd.chatImage.rawValue:
            // 安卓 `CHAT_MSG_IMG`:图片地址在 `imgUrl`,没有地址时退回文字占位。
            let imageURL = (payload["imgUrl"] as? String)
                ?? (payload["image"] as? String)
                ?? (payload["content"] as? String)
                ?? ""
            let name = Self.payloadName(payload, fallback: sender)
            DispatchQueue.main.async {
                let valid = imageURL.hasPrefix("http") ? imageURL : nil
                self.appendMessage(ChatMessage(sender: name,
                                               text: valid == nil ? "[图片]" : "  [图片]",
                                               isSelf: sender == TokenStore.shared.userId,
                                               kind: .image,
                                               imageURL: valid))
            }

        case IMService.Cmd.chatAt.rawValue:
            let content = (payload["content"] as? String) ?? (payload["msg"] as? String) ?? ""
            let target = (payload["targetUserName"] as? String) ?? (payload["toUserName"] as? String) ?? ""
            guard !content.isEmpty else { return }
            let name = Self.payloadName(payload, fallback: sender)
            let text = target.isEmpty ? content : "@\(target) \(content)"
            DispatchQueue.main.async {
                self.appendMessage(ChatMessage(sender: name,
                                               text: text,
                                               isSelf: sender == TokenStore.shared.userId))
            }

        case IMService.Cmd.roomAnnouncement.rawValue:
            let text = (payload["content"] as? String) ?? (payload["msg"] as? String) ?? ""
            guard !text.isEmpty else { return }
            DispatchQueue.main.async {
                self.appendMessage(ChatMessage(sender: "", text: text, isSelf: false,
                                               kind: .announcement))
            }

        case IMService.Cmd.platformAnnouncement.rawValue:
            let text = (payload["content"] as? String) ?? (payload["msg"] as? String) ?? ""
            guard !text.isEmpty else { return }
            DispatchQueue.main.async {
                self.appendMessage(ChatMessage(sender: "", text: text, isSelf: false,
                                               kind: .platformAnnouncement))
            }

        case IMService.Cmd.enterRoom.rawValue:
            let name = Self.payloadName(payload, fallback: sender)
            guard !name.isEmpty else { return }
            DispatchQueue.main.async {
                self.appendMessage(ChatMessage(sender: name, text: "", isSelf: false,
                                               kind: .enterRoom))
            }

        case IMService.Cmd.enterRoomFollow.rawValue:
            let name = Self.payloadName(payload, fallback: sender)
            let receive = (payload["receiveName"] as? String) ?? (payload["targetUserName"] as? String) ?? ""
            guard !name.isEmpty else { return }
            DispatchQueue.main.async {
                self.appendMessage(ChatMessage(sender: name,
                                               text: " 跟随 \(receive) 来了",
                                               isSelf: false,
                                               kind: .follow))
            }

        case IMService.Cmd.attentionUser.rawValue:
            let name = Self.payloadName(payload, fallback: sender)
            let receive = (payload["receiveName"] as? String) ?? (payload["targetUserName"] as? String) ?? "主播"
            guard !name.isEmpty else { return }
            DispatchQueue.main.async {
                self.appendMessage(ChatMessage(sender: name,
                                               text: " 关注了主播 \(receive)",
                                               isSelf: false,
                                               kind: .attention))
            }

        case IMService.Cmd.sendGift.rawValue, IMService.Cmd.sendGiftSVGA.rawValue:
            enqueueRemoteGift(sender: sender, payload: payload)

        case IMService.Cmd.estoppel.rawValue:
            // 被管理员禁言 —— 立刻禁用输入框,而不是等他打完字再失败
            DispatchQueue.main.async { self.setCanSpeak(false) }

        case IMService.Cmd.cancelEstoppel.rawValue:
            DispatchQueue.main.async { self.setCanSpeak(true) }

        case IMService.Cmd.applyUpWheat.rawValue:
            Log.liveLog("收到上麦申请 from \(sender)")

        case IMService.Cmd.upWheat.rawValue,
             IMService.Cmd.layWheat.rawValue,
             IMService.Cmd.refreshUpWheat.rawValue,
             IMService.Cmd.barleyList.rawValue:
            // 如果是自己上麦成功,把状态机推到 onSeat,后续点空麦就会走「下麦」而不是重复申请
            if cmd == IMService.Cmd.upWheat.rawValue,
               let me = TokenStore.shared.userId,
               let seatUserId = (payload["userId"] as? String) ?? (payload["user_id"] as? String),
               seatUserId == me {
                let seatIndex = Self.intValue(payload["barleyNum"]) ?? 0
                DispatchQueue.main.async { self.seatCoordinator?.markOnSeat(index: seatIndex) }
            }
            DispatchQueue.main.async { self.seatCoordinator?.refresh() }

        case IMService.Cmd.inviteRoomPk.rawValue:
            let inviterRoomId = (payload["directId"] as? String)
                ?? (payload["inviteDirectId"] as? String)
                ?? ""
            let inviterName = (payload["userName"] as? String)
                ?? (payload["nickname"] as? String)
                ?? "对方主播"
            guard !inviterRoomId.isEmpty else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let alert = UIAlertController(title: "PK 邀请",
                                              message: "\(inviterName) 邀请你进行 PK",
                                              preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "拒绝", style: .cancel) { _ in
                    Task {
                        try? await RoomPKService.audit(roomId: inviterRoomId,
                                                       invitedRoomId: self.roomId,
                                                       status: 2)
                    }
                })
                alert.addAction(UIAlertAction(title: "同意", style: .default) { _ in
                    Task {
                        do {
                            try await RoomPKService.audit(roomId: inviterRoomId,
                                                          invitedRoomId: self.roomId,
                                                          status: 1)
                            await MainActor.run { self.showToast("已同意 PK 邀请") }
                        } catch {
                            await MainActor.run { self.showError(error) }
                        }
                    }
                })
                self.present(alert, animated: true)
            }

        case IMService.Cmd.agreeRoomPk.rawValue:
            DispatchQueue.main.async { self.showToast("对方已同意 PK 邀请") }

        case IMService.Cmd.refuseRoomPk.rawValue:
            DispatchQueue.main.async { self.showToast("对方拒绝了 PK 邀请") }

        case IMService.Cmd.pkStart.rawValue:
            guard let board = PKScoreboard.make(from: JSONObject(payload)) else { return }

            // 跨房连麦:把对方主播的流拉进来。
            // 房间号在信令里可能有多个候选 key,以自检页实测为准。
            let otherRoomId = (payload["otherDirectId"] as? String)
                ?? (payload["toDirectId"] as? String)
                ?? (payload["pkDirectId"] as? String)
            let otherHostId = (payload["toUserId"] as? String)
                ?? (payload["pkUserId"] as? String)

            DispatchQueue.main.async {
                self.pkCoordinator.mount(board)
                if let otherRoomId, let otherHostId {
                    LiveService.shared.connectOtherRoom(otherRoomId: otherRoomId,
                                                        hostUserId: otherHostId)
                } else {
                    Log.warn("PK 信令缺少对方房间或主播 ID,只渲染不连麦")
                }
            }

        case IMService.Cmd.pkSync.rawValue:
            let left = Self.doubleValue(payload["userIdNum"] ?? payload["pkNum"])
            let right = Self.doubleValue(payload["toUserNum"] ?? payload["toUserIdNum"])
            DispatchQueue.main.async { self.pkCoordinator.syncScores(left: left, right: right) }

        case IMService.Cmd.penaltyStart.rawValue:
            let reason = payload["pkCauseName"] as? String
            DispatchQueue.main.async { self.pkCoordinator.setPenalty(true, reason: reason) }

        case IMService.Cmd.penaltyStop.rawValue:
            DispatchQueue.main.async { self.pkCoordinator.setPenalty(false, reason: nil) }

        case IMService.Cmd.pkStop.rawValue:
            DispatchQueue.main.async {
                LiveService.shared.disconnectOtherRoom()
                self.pkCoordinator.dismiss()
            }

        case IMService.Cmd.startPlay.rawValue:
            let track = RoomMusicTrack(JSONObject(payload))
            DispatchQueue.main.async { RoomMusicPlayback.shared.handleStart(track) }

        case IMService.Cmd.stopPlay.rawValue:
            let playStatus = Self.intValue(payload["playStatus"]) ?? 0
            DispatchQueue.main.async { RoomMusicPlayback.shared.handleStop(playStatus: playStatus) }

        case IMService.Cmd.startSing.rawValue, IMService.Cmd.stopSing.rawValue:
            let clickId = payload["originalClickId"] as? String
            RoomKTVSync.shared.notify(originalClickId: clickId)

        case IMService.Cmd.kickRoom.rawValue:
            DispatchQueue.main.async {
                self.showToast("你已被移出房间")
                self.closeTapped()
            }

        default:
            break
        }
    }

    /// 别人送的礼物:进连击队列,由 `GiftBannerView` 渲染。
    private func enqueueRemoteGift(sender: String, payload: [String: Any]) {
        let giftName = (payload["goodsName"] as? String) ?? "礼物"
        let giftId = (payload["goodsId"] as? String) ?? ""
        let count = Self.intValue(payload["goodsNum"]) ?? 1
        let senderName = (payload["nickname"] as? String) ?? sender
        let icon = payload["image"] as? String
        let animation = payload["imageEffects"] as? String

        let event = GiftComboQueue.GiftEvent(
            senderId: sender,
            senderName: senderName,
            recipientId: "host",
            recipientName: "主播",
            giftId: giftId,
            giftName: giftName,
            giftIconURL: icon,
            animationURL: animation,
            value: 0
        )

        DispatchQueue.main.async {
            for _ in 0..<max(1, count) {
                self.comboQueue.enqueue(event)
            }
        }
    }

    // MARK: - 退出

    private func leaveRoom() {
        guard isEnteredRoom else { return }

        stopHeartbeat()

        // 通知服务端「我走了」。
        // 只调 TRTC 的 exitRoom 是不够的 —— 服务端不在 TRTC 进程里,
        // 它靠这个 HTTP 接口把观众从在线列表移除,否则在线人数会一直挂着自己。
        Task {
            try? await APIClient.shared.requestVoid(
                Endpoint(path: API.Live.exit,
                         parameters: Endpoint.params(("directSeedingId", roomId)))
            )
        }

        // PK 未结束时先断开跨房连麦,否则对方房间会残留在本端
        if pkCoordinator.isActive {
            LiveService.shared.disconnectOtherRoom()
        }
        LiveService.shared.exitRoom()
        RoomMusicPlayback.shared.reset()
        IMService.shared.leaveRoom(roomId)
        comboQueue.clear()
        pkCoordinator.dismiss()
        giftPanel?.removeFromSuperview()
        seatCoordinator?.seatGrid?.removeFromSuperview()
        isEnteredRoom = false
    }

    // MARK: - Actions

    @objc private func closeTapped() {
        leaveRoom()
        navigationController?.popViewController(animated: true)
    }

    @objc private func auditButtonTapped() {
        seatCoordinator?.presentAuditSheet()
    }

    @objc private func giftRecordButtonTapped() {
        let controller = RoomGiftRecordsViewController(roomId: roomId)
        let nav = UINavigationController(rootViewController: controller)
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        present(nav, animated: true)
    }

    @objc private func extrasButtonTapped() {
        guard let detail else { return }

        let role = RoomRole(userIdentity: detail.userIdentity)
        let currentUserId = TokenStore.shared.userId ?? ""
        let isHost = detail.userIdentity == 0
            || (!detail.anchorUserId.isEmpty && detail.anchorUserId == currentUserId)
        let isAdmin = role == .admin

        let menu = RoomExtrasMenuViewController(
            roomId: roomId,
            isHost: isHost,
            isAdmin: isAdmin,
            currentBackdropId: detail.raw.string("directBackdropId", "backdropId"),
            currentDetail: detail.raw
        )
        menu.onClearScreen = { [weak self] in
            self?.messages.removeAll()
            self?.chatTableView.reloadData()
        }
        menu.onSendStockWord = { [weak self] word in
            self?.sendChat(word)
        }
        menu.onBackdropApplied = { [weak self] backdrop in
            guard let self, let url = backdrop.imageURL.flatMap(URL.init(string:)) else { return }
            self.roomBackdropView.setImage(url: url)
            self.roomBackdropView.isHidden = false
            self.showToast("房间背景已更新")
        }

        let nav = UINavigationController(rootViewController: menu)
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        present(nav, animated: true)
    }

    @objc private func redPacketButtonTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let owner = (anchorUserId?.isEmpty == false ? anchorUserId : detail?.anchorUserId) ?? ""
        let current = TokenStore.shared.userId ?? ""
        let isAnchor = detail?.userIdentity == 0 || (!owner.isEmpty && owner == current)
        let controller = RedPacketViewController(roomId: roomId, isAnchor: isAnchor)
        let nav = UINavigationController(rootViewController: controller)
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        present(nav, animated: true)
    }

    @objc private func wishButtonTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let owner = (anchorUserId?.isEmpty == false ? anchorUserId : detail?.anchorUserId) ?? ""
        let current = TokenStore.shared.userId ?? ""
        let isAnchor = detail?.userIdentity == 0 || (!owner.isEmpty && owner == current)
        let controller = WishlistViewController(roomId: roomId,
                                                anchorUserId: owner,
                                                isAnchor: isAnchor)
        let nav = UINavigationController(rootViewController: controller)
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        present(nav, animated: true)
    }

    /// 点在线人数 → 打开人员面板(观众 / 贡献榜)。
    @objc private func peopleTapped() {
        let sheet = RoomPeopleSheet(roomId: roomId)
        sheet.onSelectUser = { [weak self] userId, nickname, avatar in
            self?.showUserCard(userId: userId, nickname: nickname, avatar: avatar)
        }
        sheet.present(in: view)
    }

    private func showUserCard(userId: String, nickname: String?, avatar: String?) {
        guard !userId.isEmpty else { return }

        let card = UserCardView(userId: userId, nickname: nickname, avatar: avatar)
        card.onAction = { [weak self] action in
            switch action {
            case "gift":
                self?.giftTapped()
            case "message":
                self?.openPrivateChat(userId: userId, nickname: nickname, avatar: avatar)
            case "profile":
                let controller = UserProfileViewController(userId: userId)
                self?.navigationController?.pushViewController(controller, animated: true)
            default:
                break
            }
        }
        card.present(in: view)
    }

    /// 从用户卡片发起私信。
    private func openPrivateChat(userId: String, nickname: String?, avatar: String?) {
        guard !userId.isEmpty else { return }
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        guard userId != TokenStore.shared.userId else {
            showToast("不能给自己发私信")
            return
        }

        showLoading("检查私信权限")
        Task {
            do {
                let blocked = try await UserExtendService.isChatBlocked(toUserId: userId)
                await MainActor.run {
                    self.hideLoading()
                    if blocked {
                        self.showToast("对方已禁止私信")
                        return
                    }
                    let detail = ChatDetailViewController(peerId: userId,
                                                          peerName: nickname,
                                                          peerAvatar: avatar)
                    detail.hidesBottomBarWhenPushed = true
                    self.navigationController?.pushViewController(detail, animated: true)
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    @objc private func giftTapped() {
        let panel = GiftPanelView()
        panel.onSend = { [weak self] gift, count in
            self?.sendGift(gift, count: count)
        }
        giftPanel = panel
        panel.present(in: view)
    }

    /// 送礼。
    ///
    /// 与 Android `RoomSendGiftPresenter.sendRoomGiftRequest` 一致:
    /// 一次请求发 N 个 → 成功后本地入连击队列 → IM 广播。
    /// 顺序刻意是「先成功再播动画」,避免余额不足时礼物已经飘出去。
    private func sendGift(_ gift: GiftItem, count: Int) {
        let recipient = anchorUserId ?? detail?.anchorUserId ?? ""

        Task {
            do {
                let result = try await GiftService.send(gift: gift,
                                                        recipientId: recipient,
                                                        count: count,
                                                        roomId: roomId)

                await MainActor.run {
                    self.comboQueue.enqueue(GiftComboQueue.GiftEvent(
                        senderId: TokenStore.shared.userId ?? "me",
                        senderName: AuthManager.shared.currentUser?.displayName ?? "我",
                        recipientId: recipient,
                        recipientName: "主播",
                        giftId: result.giftId,
                        giftName: result.giftName,
                        giftIconURL: gift.iconURL,
                        animationURL: gift.animationURL,
                        value: gift.price
                    ))

                    GiftService.broadcast(gift: gift,
                                          recipientId: recipient,
                                          count: count,
                                          roomId: roomId)
                }
            } catch {
                await MainActor.run { self.showError(error) }
            }
        }
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        // 只在手势结束时判定,避免滑动过程中反复触发切换
        guard gesture.state == .ended else { return }
        guard let context = swipeContext else {
            // 从深链/推送进入的房间没有列表上下文,不支持滑动切换
            return
        }

        let translation = gesture.translation(in: view)
        let velocity = gesture.velocity(in: view)

        // 只处理竖向为主的滑动。代价是斜向手势不触发,
        // 但能避免和横向的礼物面板、上下滑麦位手势打架。
        guard abs(translation.y) > abs(translation.x) else { return }

        let direction = SwipeSwitchDecider.decide(
            translationY: translation.y,
            velocityY: velocity.y,
            hasPrevious: context.index > 0,
            hasNext: context.index < context.rooms.count - 1,
            canSwipe: canSwipeRoom
        )

        guard let target = SwipeSwitchDecider.targetIndex(current: context.index,
                                                          direction: direction,
                                                          total: context.rooms.count) else {
            return
        }

        // 先干净退出当前房间(断 TRTC / 退 IM 群 / 清礼物队列),再替换栈顶
        leaveRoom()
        RoomSwitcher.switchTo(rooms: context.rooms, index: target, in: navigationController)
    }

    private func sendChat(_ text: String) {
        guard canSpeak else {
            showToast("你已被禁言")
            return
        }

        let me = AuthManager.shared.currentUser
        let myName = (me?.nickname?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? (me?.nickname ?? "")
            : (TokenStore.shared.userId ?? "me")
        appendMessage(ChatMessage(sender: myName, text: text, isSelf: true))
        var payload: [String: Any] = ["content": text, "userName": myName]
        if let avatar = me?.image, !avatar.isEmpty {
            payload["userAvatar"] = avatar
        }
        IMService.shared.sendRoomMessage(roomId: roomId,
                                         cmd: IMService.Cmd.chatMessage.rawValue,
                                         payload: payload)

        // 安卓 IMUtils 在发送成功后会把整条自定义消息 JSON 记到服务端,
        // 供新进房用户回放最近 1 分钟公屏。iOS 同样补一条。
        if let data = try? JSONSerialization.data(withJSONObject: payload),
           let json = String(data: data, encoding: .utf8) {
            Task {
                do {
                    try await RoomManageService.recordChat(roomId: self.roomId, message: json)
                } catch {
                    Log.warn("记录公屏失败:\((error as? LocalizedError)?.errorDescription ?? "")")
                }
            }
        }
    }

    /// 更新发言权限。进房时按角色初始化,运行中由 IM 的禁言/解禁信令驱动。
    private func setCanSpeak(_ value: Bool) {
        guard canSpeak != value else { return }
        canSpeak = value
        inputField.isEnabled = value
        inputField.attributedPlaceholder = NSAttributedString(
            string: value ? "说点什么…" : "你已被禁言",
            attributes: [.foregroundColor: UIColor.white.withAlphaComponent(0.5)]
        )
        if !value {
            inputField.resignFirstResponder()
            showToast("你已被禁言")
        }
    }

    private func appendMessage(_ message: ChatMessage) {
        messages.append(message)
        if messages.count > 200 { messages.removeFirst(messages.count - 200) }
        chatTableView.reloadData()

        guard !messages.isEmpty else { return }
        let last = IndexPath(row: messages.count - 1, section: 0)
        chatTableView.scrollToRow(at: last, at: .bottom, animated: true)
    }

    // MARK: - 类型转换

    private static func intValue(_ any: Any?) -> Int? {
        if let value = any as? Int { return value }
        if let value = any as? NSNumber { return value.intValue }
        if let value = any as? String { return Int(value) }
        return nil
    }

    private static func doubleValue(_ any: Any?) -> Double? {
        if let value = any as? Double { return value }
        if let value = any as? Int { return Double(value) }
        if let value = any as? NSNumber { return value.doubleValue }
        if let value = any as? String { return Double(value) }
        return nil
    }

    /// 公屏消息里的展示名。`sender` 是用户 ID,载荷里通常带 `userName`。
    static func payloadName(_ payload: [String: Any], fallback: String) -> String {
        let keys = ["userName", "nickname", "nickName", "name"]
        for key in keys {
            if let value = payload[key] as? String {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }
        return fallback
    }
}

// MARK: - UITextFieldDelegate

extension RoomViewController: UITextFieldDelegate {

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        let text = textField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty else { return false }
        sendChat(text)
        textField.text = ""
        return true
    }
}

// MARK: - 公屏

extension RoomViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        messages.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "chat", for: indexPath)
        let message = messages[indexPath.row]

        var config = cell.defaultContentConfiguration()
        config.attributedText = message.rendered
        config.textProperties.numberOfLines = 0
        cell.contentConfiguration = config
        cell.backgroundColor = .clear
        cell.selectionStyle = .none
        cell.transform = CGAffineTransform(scaleX: 1, y: -1)
        return cell
    }

    /// 点击图片公屏打开大图(与安卓 `GPreviewActivity` 对应)。
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard messages.indices.contains(indexPath.row),
              let imageURL = messages[indexPath.row].imageURL, !imageURL.isEmpty else { return }
        let browser = PhotoBrowserViewController(images: [imageURL], startIndex: 0)
        browser.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(browser, animated: true)
    }
}

// MARK: - 模型

struct ChatMessage {

    /// 公屏消息类型,对齐安卓 `RoomCustomMessage`。
    enum Kind: Equatable {
        case chat
        case image
        /// 房间公告(`room_announcement`,蓝色)
        case announcement
        /// 平台公告(`pt_room_announcement`,橙色)
        case platformAnnouncement
        /// 进入房间
        case enterRoom
        /// 跟随进房
        case follow
        /// 关注主播
        case attention
    }

    let sender: String
    let text: String
    let isSelf: Bool
    var kind: Kind = .chat
    var imageURL: String? = nil

    var rendered: NSAttributedString {
        let result = NSMutableAttributedString()
        let nameColor = isSelf ? Theme.Color.gold : Theme.Color.brand

        func append(_ string: String, color: UIColor) {
            result.append(NSAttributedString(string: string, attributes: [
                .foregroundColor: color,
                .font: Theme.Font.footnote
            ]))
        }

        switch kind {
        case .chat, .image:
            append("\(sender)  ", color: nameColor)
            append(text, color: kind == .image ? Theme.Color.gold : .white)
        case .announcement:
            append(text, color: UIColor(hex: 0x52C8F7))
        case .platformAnnouncement:
            append(text, color: UIColor(hex: 0xFFBF6D))
        case .enterRoom:
            append("欢迎 ", color: UIColor(white: 1, alpha: 0.75))
            append(sender, color: nameColor)
            append(" 进入房间", color: UIColor(white: 1, alpha: 0.55))
        case .follow, .attention:
            append(sender, color: nameColor)
            append(text, color: UIColor(white: 1, alpha: 0.85))
        }
        return result
    }
}
