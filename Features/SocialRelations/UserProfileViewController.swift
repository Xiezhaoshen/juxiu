import UIKit
import AVFoundation

/// 用户主页(他人 / 自己)。
///
/// 对应 Android `user-lib/activity/UserDetailsActivity` 中与资料、社交关系
/// 相关的部分。数据来自 `user/userExtend/otherUserCenter`(GET, `toUserId`)。
///
/// 已覆盖:
/// - 头像 / 昵称 / 靓号 / 性别 / 签名 / 关注状态
/// - 关注数、粉丝数、访客数;点击进入对应列表
/// - 兴趣标签、星座、身高体重、擅长、公会、铭牌等文本资料
/// - 语音介绍(他人可播放,自己可管理)
/// - 相册(查看大图,自己可管理)
/// - 挚友 / 拍拍关系入口
///
/// **未覆盖**:动态、礼物墙、拉黑/举报。聊天页当前分支不存在,不接聊天。
final class UserProfileViewController: BaseViewController {

    private let userId: String
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let refreshControl = UIRefreshControl()

    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let idLabel = UILabel()
    private let signatureLabel = UILabel()
    private let followButton = UIButton(type: .system)
    private let statsStack = UIStackView()
    private let followingValueLabel = UILabel()
    private let fansValueLabel = UILabel()
    private let visitorValueLabel = UILabel()
    private let visitorButton = UIButton(type: .custom)

    private var detailCard: UIView?
    private let detailLabel = UILabel()
    private let voiceButton = UIButton(type: .custom)
    private let friendEntry = UIButton(type: .custom)
    private let relieveEntry = UIButton(type: .custom)
    private var relieveStatus: BestFriendRelieveStatus?
    private var blacklistButton: UIButton?
    private var isShielding = false

    private var albumSection: UIView?
    private let albumEmptyLabel = UILabel()
    private let albumCollectionView: UICollectionView

    private var profile: SocialProfileSnapshot?
    private var albumImages: [ProfileEditAlbumImage] = []
    private var isFollowing = false
    private var followingCount = 0
    private var fansCount = 0
    private var visitorCount = 0

    private var isLoading = false
    private var hasAppeared = false

    private var player: AVPlayer?
    private var playbackTimer: Timer?
    private var isPlaying = false
    private var currentVoiceURL: String?
    private var voiceURL: String?
    private var voiceDuration: Int = 0

    private var currentUserId: String {
        AuthManager.shared.currentUser?.id ?? ""
    }

    private var isSelf: Bool {
        !currentUserId.isEmpty && currentUserId == userId
    }

    init(userId: String) {
        self.userId = userId

        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 80, height: 80)
        layout.minimumLineSpacing = 8
        layout.sectionInset = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 8)
        self.albumCollectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "用户主页"

        if isSelf {
            navigationItem.rightBarButtonItem = UIBarButtonItem(
                title: "编辑",
                style: .plain,
                target: self,
                action: #selector(editTapped)
            )
        }

        setupUI()
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if hasAppeared { reload() }
        hasAppeared = true
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopPlayback()
    }

    deinit {
        playbackTimer?.invalidate()
    }

    // MARK: - 构建

    private func setupUI() {
        scrollView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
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
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16)
        ])

        contentStack.addArrangedSubview(makeHeaderCard())
        contentStack.addArrangedSubview(makeDetailCard())
        contentStack.addArrangedSubview(makeVoiceButton())
        contentStack.addArrangedSubview(makeFriendEntry())
        if !isSelf {
            contentStack.addArrangedSubview(makeRelieveEntry())
        }
        contentStack.addArrangedSubview(makeDynamicEntry())
        if !isSelf {
            contentStack.addArrangedSubview(makeGiftWallEntry())
            contentStack.addArrangedSubview(makeSendGiftEntry())
            contentStack.addArrangedSubview(makeBlacklistEntry())
            contentStack.addArrangedSubview(makeReportEntry())
        }
        contentStack.addArrangedSubview(makeAlbumSection())
        albumSection?.isHidden = true
    }

    private func makeHeaderCard() -> UIView {
        let card = makeCard()

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 40
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false

        nameLabel.font = Theme.Font.headline
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.textAlignment = .center
        nameLabel.numberOfLines = 2

        idLabel.font = Theme.Font.caption
        idLabel.textColor = Theme.Color.textTertiary
        idLabel.textAlignment = .center

        signatureLabel.font = Theme.Font.footnote
        signatureLabel.textColor = Theme.Color.textSecondary
        signatureLabel.textAlignment = .center
        signatureLabel.numberOfLines = 0

        followButton.setTitle("关注", for: .normal)
        followButton.titleLabel?.font = Theme.Font.bodyMedium
        followButton.layer.cornerRadius = 18
        followButton.heightAnchor.constraint(equalToConstant: 36).isActive = true
        followButton.widthAnchor.constraint(equalToConstant: 120).isActive = true
        followButton.addTarget(self, action: #selector(followTapped), for: .touchUpInside)

        let headerStack = UIStackView(arrangedSubviews: [avatarView, nameLabel, idLabel, signatureLabel, followButton])
        headerStack.axis = .vertical
        headerStack.alignment = .center
        headerStack.spacing = 8
        headerStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(headerStack)

        statsStack.axis = .horizontal
        statsStack.distribution = .fillEqually
        statsStack.spacing = 4
        statsStack.translatesAutoresizingMaskIntoConstraints = false

        // 头像尺寸
        avatarView.widthAnchor.constraint(equalToConstant: 80).isActive = true
        avatarView.heightAnchor.constraint(equalToConstant: 80).isActive = true

        // 统计:关注 / 粉丝 / 访客(访客仅自己可见,与 Android 一致)
        let followingButton = makeStatButton(title: "关注", valueLabel: followingValueLabel, action: #selector(followingTapped))
        let fansButton = makeStatButton(title: "粉丝", valueLabel: fansValueLabel, action: #selector(fansTapped))
        visitorButton.addTarget(self, action: #selector(visitorTapped), for: .touchUpInside)
        configureStatButton(visitorButton, title: "访客", valueLabel: visitorValueLabel)

        statsStack.addArrangedSubview(followingButton)
        statsStack.addArrangedSubview(fansButton)
        statsStack.addArrangedSubview(visitorButton)
        visitorButton.isHidden = !isSelf

        let footerStack = UIStackView(arrangedSubviews: [statsStack])
        footerStack.axis = .vertical
        footerStack.spacing = 12
        footerStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(footerStack)

        NSLayoutConstraint.activate([
            headerStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 22),
            headerStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            headerStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),

            footerStack.topAnchor.constraint(equalTo: headerStack.bottomAnchor, constant: 16),
            footerStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            footerStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            footerStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16)
        ])

        return card
    }

    private func makeDetailCard() -> UIView {
        let card = makeCard()
        detailCard = card
        let title = UILabel()
        title.text = "个人资料"
        title.font = Theme.Font.caption
        title.textColor = Theme.Color.textTertiary

        detailLabel.font = Theme.Font.footnote
        detailLabel.textColor = Theme.Color.textSecondary
        detailLabel.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [title, detailLabel])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16)
        ])
        return card
    }

    private func makeVoiceButton() -> UIButton {
        configureEntryButton(voiceButton, title: "语音介绍", action: #selector(voiceTapped))
        voiceButton.isHidden = true
        return voiceButton
    }

    private func makeFriendEntry() -> UIButton {
        let button = UIButton(type: .custom)
        configureEntryButton(button, title: "挚友 / 拍拍关系", action: #selector(friendTapped))
        return button
    }

    private func makeRelieveEntry() -> UIButton {
        configureEntryButton(relieveEntry, title: "解除挚友关系", action: #selector(relieveTapped))
        relieveEntry.isHidden = true
        return relieveEntry
    }

    private func renderRelieveEntry() {
        guard !isSelf, let status = relieveStatus else {
            relieveEntry.isHidden = true
            return
        }
        switch status.status {
        case 2:
            let suffix = status.surplusDuration.map { "（\($0)）" } ?? ""
            setEntryTitle("取消解除挚友关系\(suffix)", on: relieveEntry)
            relieveEntry.isHidden = false
        case 1:
            setEntryTitle("解除挚友关系", on: relieveEntry)
            relieveEntry.isHidden = false
        default:
            relieveEntry.isHidden = true
        }
    }

    @objc private func relieveTapped() {
        guard let status = relieveStatus else { return }
        if status.status == 2 {
            let alert = UIAlertController(title: "取消解除挚友关系",
                                          message: "确定取消解除申请吗？",
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            alert.addAction(UIAlertAction(title: "确定", style: .default) { [weak self] _ in
                guard let self else { return }
                Task {
                    do {
                        try await SocialRelationsService.deleteBestFriendRelieve(userId: self.userId)
                        await MainActor.run {
                            self.showToast("已取消解除")
                            self.reload()
                        }
                    } catch {
                        await MainActor.run { self.showError(error) }
                    }
                }
            })
            present(alert, animated: true)
        } else if status.status == 1 {
            let alert = UIAlertController(
                title: "解除挚友关系",
                message: "解除关系会进入2小时冷静期，期间可以取消解除。2小时后会确定解除，对方将从你的挚友列表消失，是否确定解除？",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            alert.addAction(UIAlertAction(title: "确定", style: .destructive) { [weak self] _ in
                guard let self else { return }
                Task {
                    do {
                        try await SocialRelationsService.addBestFriendRelieve(userId: self.userId)
                        await MainActor.run {
                            self.showToast("已申请解除挚友关系")
                            self.reload()
                        }
                    } catch {
                        await MainActor.run { self.showError(error) }
                    }
                }
            })
            present(alert, animated: true)
        }
    }

    private func makeDynamicEntry() -> UIButton {
        let button = UIButton(type: .custom)
        configureEntryButton(button, title: "TA 的动态", action: #selector(dynamicTapped))
        return button
    }

    private func makeGiftWallEntry() -> UIButton {
        let button = UIButton(type: .custom)
        configureEntryButton(button, title: "TA 的礼物", action: #selector(giftWallTapped))
        return button
    }

    @objc private func giftWallTapped() {
        guard !userId.isEmpty else { return }
        let controller = MyGiftsViewController(userId: userId)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    private func makeSendGiftEntry() -> UIButton {
        let button = UIButton(type: .custom)
        configureEntryButton(button, title: "送礼物", action: #selector(sendGiftTapped))
        return button
    }

    @objc private func sendGiftTapped() {
        guard !userId.isEmpty else { return }
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let panel = GiftPanelView()
        panel.onSend = { [weak self] gift, count in
            guard let self else { return }
            self.showLoading("赠送中")
            Task {
                do {
                    let result = try await GiftService.send(gift: gift,
                                                            recipientId: self.userId,
                                                            count: count,
                                                            roomId: "")
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("已赠送 \(result.giftName) × \(result.count)")
                    }
                } catch {
                    await MainActor.run {
                        self.hideLoading()
                        self.showError(error)
                    }
                }
            }
        }
        panel.present(in: view)
    }

    private func makeReportEntry() -> UIButton {
        let button = UIButton(type: .custom)
        configureEntryButton(button, title: "举报该用户", action: #selector(reportTapped))
        return button
    }

    private func makeBlacklistEntry() -> UIButton {
        let button = UIButton(type: .custom)
        configureEntryButton(button, title: "拉黑该用户", action: #selector(blacklistTapped))
        blacklistButton = button
        return button
    }

    @objc private func blacklistTapped() {
        guard !userId.isEmpty else { return }
        let blocking = !isShielding
        let title = blocking ? "拉黑该用户" : "解除拉黑"
        let message = blocking
            ? "拉黑后将不再收到对方的消息，确定吗？"
            : "确定解除对 TA 的拉黑吗？"
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: blocking ? .destructive : .default) { [weak self] _ in
            guard let self else { return }
            Task {
                do {
                    if blocking {
                        try await SupportService.addBlacklist(userId: self.userId)
                    } else {
                        try await SupportService.removeBlacklist(userId: self.userId)
                    }
                    await MainActor.run {
                        self.isShielding = blocking
                        if let button = self.blacklistButton {
                            self.setEntryTitle(blocking ? "解除拉黑" : "拉黑该用户", on: button)
                        }
                        self.showToast(blocking ? "已拉黑" : "已解除拉黑")
                    }
                } catch {
                    await MainActor.run { self.showError(error) }
                }
            }
        })
        present(alert, animated: true)
    }

    @objc private func reportTapped() {
        guard !userId.isEmpty else { return }
        let controller = ReportViewController(type: .user, userId: userId)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func dynamicTapped() {
        guard !userId.isEmpty else {
            showToast("用户信息无效")
            return
        }
        let controller = SquareViewController(userId: userId, showsFeedTabs: false, showsCompose: false)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    private func makeAlbumSection() -> UIView {
        let card = makeCard()
        albumSection = card

        let title = UILabel()
        title.text = "相册"
        title.font = Theme.Font.bodyMedium
        title.textColor = Theme.Color.textPrimary

        let manageButton = UIButton(type: .system)
        manageButton.setTitle("管理", for: .normal)
        manageButton.titleLabel?.font = Theme.Font.footnote
        manageButton.setTitleColor(Theme.Color.brand, for: .normal)
        manageButton.isHidden = !isSelf
        manageButton.addTarget(self, action: #selector(manageAlbumTapped), for: .touchUpInside)

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let headerRow = UIStackView(arrangedSubviews: [title, spacer, manageButton])
        headerRow.axis = .horizontal
        headerRow.alignment = .center

        albumEmptyLabel.text = "暂无照片"
        albumEmptyLabel.font = Theme.Font.footnote
        albumEmptyLabel.textColor = Theme.Color.textTertiary
        albumEmptyLabel.isHidden = true

        albumCollectionView.backgroundColor = .clear
        albumCollectionView.showsHorizontalScrollIndicator = false
        albumCollectionView.dataSource = self
        albumCollectionView.delegate = self
        albumCollectionView.register(ProfileEditPhotoCell.self,
                                     forCellWithReuseIdentifier: ProfileEditPhotoCell.reuseID)
        albumCollectionView.heightAnchor.constraint(equalToConstant: 80).isActive = true

        let stack = UIStackView(arrangedSubviews: [headerRow, albumEmptyLabel, albumCollectionView])
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14)
        ])
        return card
    }

    private func makeCard() -> UIView {
        let card = UIView()
        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerLarge
        return card
    }

    private func makeStatButton(title: String, valueLabel: UILabel, action: Selector) -> UIButton {
        let button = UIButton(type: .custom)
        configureStatButton(button, title: title, valueLabel: valueLabel)
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    private func configureStatButton(_ button: UIButton, title: String, valueLabel: UILabel) {
        valueLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 18, weight: .semibold)
        valueLabel.textColor = Theme.Color.textPrimary
        valueLabel.textAlignment = .center
        valueLabel.text = "0"

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = Theme.Font.caption
        titleLabel.textColor = Theme.Color.textTertiary
        titleLabel.textAlignment = .center

        let stack = UIStackView(arrangedSubviews: [valueLabel, titleLabel])
        stack.axis = .vertical
        stack.spacing = 4
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: button.topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -4),
            stack.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: button.trailingAnchor)
        ])
    }

    private func configureEntryButton(_ button: UIButton, title: String, action: Selector) {
        button.backgroundColor = Theme.Color.surface
        button.layer.cornerRadius = Theme.Metric.cornerMedium
        button.heightAnchor.constraint(equalToConstant: 52).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)

        let titleLabel = UILabel()
        titleLabel.tag = 101
        titleLabel.text = title
        titleLabel.font = Theme.Font.body
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(titleLabel)

        let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
        chevron.tintColor = Theme.Color.textTertiary
        chevron.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(chevron)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 14),
            titleLabel.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -8),

            chevron.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -14),
            chevron.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 12),
            chevron.heightAnchor.constraint(equalToConstant: 16)
        ])
    }

    private func setEntryTitle(_ title: String, on button: UIButton) {
        (button.viewWithTag(101) as? UILabel)?.text = title
    }

    // MARK: - 加载

    @objc private func pullToRefresh() {
        reload()
    }

    private func reload() {
        guard !isLoading, !userId.isEmpty else {
            refreshControl.endRefreshing()
            return
        }
        isLoading = true
        Task {
            do {
                let profile = try await SocialRelationsService.fetchProfile(userId: userId)
                await MainActor.run {
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.apply(profile)
                }
                if !isSelf {
                    if let status = try? await SocialRelationsService.fetchBestFriendRelieveStatus(userId: userId) {
                        await MainActor.run {
                            self.relieveStatus = status
                            self.renderRelieveEntry()
                        }
                    } else {
                        await MainActor.run {
                            self.relieveStatus = nil
                            self.renderRelieveEntry()
                        }
                    }
                }
                await loadAlbum()
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.showError(error)
                }
            }
        }
    }

    private func loadAlbum() async {
        do {
            let images = try await ProfileEditService.fetchAlbum(userId: userId)
            await MainActor.run {
                self.albumImages = images
                self.albumCollectionView.reloadData()
                self.albumEmptyLabel.isHidden = !images.isEmpty
                self.albumCollectionView.isHidden = images.isEmpty
                self.albumSection?.isHidden = !self.isSelf && images.isEmpty
            }
        } catch {
            await MainActor.run {
                self.albumImages = []
                self.albumCollectionView.reloadData()
                self.albumEmptyLabel.isHidden = false
                self.albumCollectionView.isHidden = true
                self.albumSection?.isHidden = !self.isSelf
                Log.warn("相册加载失败:\((error as? LocalizedError)?.errorDescription ?? "")")
            }
        }
    }

    private func apply(_ profile: SocialProfileSnapshot) {
        self.profile = profile
        isShielding = profile.isShielding
        if let button = blacklistButton {
            setEntryTitle(isShielding ? "解除拉黑" : "拉黑该用户", on: button)
        }

        avatarView.setImage(url: profile.avatar.flatMap(URL.init(string:)))
        nameLabel.text = profile.nickname
        idLabel.text = profile.idText
        signatureLabel.text = (profile.signature ?? "").isEmpty
            ? "这个人很神秘，什么都没有留下"
            : profile.signature

        isFollowing = profile.isAtt
        followingCount = profile.attentionNum
        fansCount = profile.fansNum
        visitorCount = profile.visitorNum

        let detailLines = buildDetailLines(profile)
        detailLabel.text = detailLines.isEmpty ? "还没有填写更多资料" : detailLines.joined(separator: "\n")
        detailCard?.isHidden = false

        voiceURL = profile.voiceUrl
        voiceDuration = profile.voiceDuration ?? 0
        stopPlayback()
        renderVoiceButton()

        renderStats()
        renderFollowButton()
    }

    private func buildDetailLines(_ profile: SocialProfileSnapshot) -> [String] {
        var lines: [String] = []
        if !profile.interestTags.isEmpty {
            lines.append("兴趣：\(profile.interestTags.joined(separator: "、"))")
        }
        if let starSign = profile.starSign, !starSign.isEmpty {
            lines.append("星座：\(starSign)")
        }
        if let stature = profile.stature, !stature.isEmpty {
            lines.append("身高：\(stature)cm")
        }
        if let weight = profile.weight, !weight.isEmpty {
            lines.append("体重：\(weight)kg")
        }
        if let speciality = profile.speciality, !speciality.isEmpty {
            lines.append("擅长：\(speciality)")
        }
        if let birthday = profile.birthday, !birthday.isEmpty {
            lines.append("生日：\(birthday)")
        }
        if let province = profile.provinceName, !province.isEmpty {
            lines.append("地区：\(province)")
        }
        if let union = profile.unionName, !union.isEmpty {
            lines.append("公会：\(union)")
        }
        if let nameplate = profile.nameplateName, !nameplate.isEmpty {
            lines.append("铭牌：\(nameplate)")
        }
        if let king = profile.kingName, !king.isEmpty {
            lines.append("王号：\(king)")
        }
        return lines
    }

    private func renderStats() {
        followingValueLabel.text = "\(followingCount)"
        fansValueLabel.text = "\(fansCount)"
        visitorValueLabel.text = "\(visitorCount)"
    }

    private func renderFollowButton() {
        followButton.isHidden = isSelf
        guard !isSelf else { return }

        let title = isFollowing ? "已关注" : "+ 关注"
        followButton.setTitle(title, for: .normal)
        if isFollowing {
            followButton.backgroundColor = Theme.Color.surfaceElevated
            followButton.setTitleColor(Theme.Color.textSecondary, for: .normal)
        } else {
            followButton.backgroundColor = Theme.Color.brand
            followButton.setTitleColor(.white, for: .normal)
        }
    }

    private func renderVoiceButton() {
        let hasVoice = !(voiceURL ?? "").isEmpty
        voiceButton.isHidden = !hasVoice && !isSelf
        if isSelf {
            setEntryTitle(hasVoice ? "语音介绍（点击管理）" : "录制语音介绍", on: voiceButton)
        } else if hasVoice {
            let duration = voiceDuration > 0 ? "\(voiceDuration)S" : ""
            voiceButton.setTitle(nil, for: .normal)
            setEntryTitle(isPlaying ? "语音介绍 · 暂停播放" : "语音介绍 · \(duration) 点击播放", on: voiceButton)
        }
    }

    // MARK: - 关注

    @objc private func followTapped() {
        guard !isSelf else { return }
        Task {
            do {
                let following = try await SocialService.toggleFollow(
                    userId: userId,
                    currentlyFollowing: isFollowing
                )
                await MainActor.run {
                    self.isFollowing = following
                    self.fansCount = max(0, self.fansCount + (following ? 1 : -1))
                    self.renderStats()
                    self.renderFollowButton()
                }
            } catch {
                await MainActor.run { self.showError(error) }
            }
        }
    }

    @objc private func followingTapped() {
        let controller = MyAttentionViewController(mode: .following, ownerUserId: userId)
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func fansTapped() {
        let controller = MyAttentionViewController(mode: .fans, ownerUserId: userId)
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func visitorTapped() {
        guard isSelf else { return }
        navigationController?.pushViewController(MyVisitorViewController(), animated: true)
    }

    // MARK: - 入口

    @objc private func editTapped() {
        navigationController?.pushViewController(ProfileEditViewController(), animated: true)
    }

    @objc private func voiceTapped() {
        if isSelf {
            let controller = VoiceIntroViewController(
                voiceUrl: voiceURL,
                voiceDuration: voiceDuration
            ) { [weak self] url, duration in
                self?.voiceURL = url
                self?.voiceDuration = duration ?? 0
                self?.renderVoiceButton()
            }
            navigationController?.pushViewController(controller, animated: true)
            return
        }
        togglePlayback()
    }

    @objc private func friendTapped() {
        let controller = UserFriendViewController(userId: userId)
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func manageAlbumTapped() {
        let controller = PhotoAlbumViewController(userId: userId, isEditable: true)
        navigationController?.pushViewController(controller, animated: true)
    }

    // MARK: - 语音播放

    private func togglePlayback() {
        guard let text = voiceURL, !text.isEmpty, let url = URL(string: text) else { return }

        if isPlaying {
            stopPlayback()
            renderVoiceButton()
            return
        }

        stopPlayback()
        let player = AVPlayer(url: url)
        self.player = player
        currentVoiceURL = text
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
        isPlaying = true
        renderVoiceButton()

        playbackTimer?.invalidate()
        playbackTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, let player = self.player else { return }
            let elapsed = player.currentTime().seconds
            guard elapsed.isFinite else { return }
            if self.voiceDuration > 0, elapsed >= Double(self.voiceDuration) - 0.15 {
                self.stopPlayback()
                self.renderVoiceButton()
            }
        }
    }

    private func stopPlayback() {
        playbackTimer?.invalidate()
        playbackTimer = nil
        player?.pause()
        player = nil
        isPlaying = false
        currentVoiceURL = nil
    }
}

// MARK: - 相册

extension UserProfileViewController: UICollectionViewDataSource, UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        albumImages.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: ProfileEditPhotoCell.reuseID,
            for: indexPath
        )
        if let cell = cell as? ProfileEditPhotoCell, albumImages.indices.contains(indexPath.item) {
            cell.configure(imageURL: albumImages[indexPath.item].image)
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        let urls = albumImages.map(\.image).filter { !$0.isEmpty }
        guard !urls.isEmpty else { return }
        let controller = PhotoBrowserViewController(images: urls,
                                                    startIndex: min(indexPath.item, urls.count - 1))
        navigationController?.pushViewController(controller, animated: true)
    }
}
