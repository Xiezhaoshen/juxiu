import UIKit

/// 「挚友关系」面板。
///
/// 对应 Android `UserFriendChildFragment`:
/// - `GET user/userExtend/bestFriendBy` (`toUserId`)
/// - 头部:左侧主页归属者 + 右侧 CP;无 CP 时显示「虚位以待」
/// - 列表:其他挚友(`friendList`)
final class BestFriendPanelViewController: BaseViewController, SocialReloadable {

    private let userId: String
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let refreshControl = UIRefreshControl()
    private var isLoading = false

    init(userId: String) {
        self.userId = userId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        reloadData()
    }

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
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16)
        ])
    }

    @objc private func pullToRefresh() {
        reloadData()
    }

    func reloadData() {
        guard !isLoading else { return }
        isLoading = true
        Task { await load() }
    }

    private func load() async {
        do {
            let snapshot = try await SocialRelationsService.fetchBestFriend(userId: userId)
            await MainActor.run {
                self.isLoading = false
                self.refreshControl.endRefreshing()
                self.render(snapshot)
            }
        } catch {
            await MainActor.run {
                self.isLoading = false
                self.refreshControl.endRefreshing()
                if self.contentStack.arrangedSubviews.isEmpty {
                    self.contentStack.addArrangedSubview(self.makeEmptyLabel("加载失败，下拉重试"))
                }
                self.showError(error)
            }
        }
    }

    // MARK: - 渲染

    private func render(_ snapshot: BestFriendSnapshot) {
        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        contentStack.addArrangedSubview(makeHeaderCard(snapshot))
        contentStack.addArrangedSubview(makeSectionTitle("其他挚友"))

        if snapshot.friends.isEmpty {
            contentStack.addArrangedSubview(makeEmptyLabel("暂无其他挚友"))
        } else {
            for friend in snapshot.friends {
                contentStack.addArrangedSubview(makeRelationRow(friend))
            }
        }
    }

    private func makeHeaderCard(_ snapshot: BestFriendSnapshot) -> UIView {
        let card = UIView()
        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerLarge

        let left = makeUserTile(userId: snapshot.leftUserId,
                                name: snapshot.leftUserName,
                                avatar: snapshot.leftUserAvatar,
                                isPlaceholder: snapshot.leftUserId.isEmpty)
        let right = makeUserTile(userId: snapshot.rightUserId ?? "",
                                 name: snapshot.rightUserName ?? "虚位以待",
                                 avatar: snapshot.rightUserAvatar,
                                 isPlaceholder: !snapshot.hasPartner)

        let heart = UIImageView(image: UIImage(systemName: "heart.fill"))
        heart.tintColor = Theme.Color.brand
        heart.contentMode = .scaleAspectFit
        heart.translatesAutoresizingMaskIntoConstraints = false
        heart.widthAnchor.constraint(equalToConstant: 26).isActive = true
        heart.heightAnchor.constraint(equalToConstant: 26).isActive = true

        let heartWrap = UIView()
        heartWrap.addSubview(heart)
        heartWrap.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            heart.centerXAnchor.constraint(equalTo: heartWrap.centerXAnchor),
            heart.centerYAnchor.constraint(equalTo: heartWrap.centerYAnchor),
            heartWrap.widthAnchor.constraint(equalToConstant: 34)
        ])

        let pairRow = UIStackView(arrangedSubviews: [left, heartWrap, right])
        pairRow.axis = .horizontal
        pairRow.alignment = .center
        pairRow.spacing = 6

        let summaryLabel = UILabel()
        summaryLabel.text = snapshot.hasPartner ? snapshot.partnerSummary : "还没有建立挚友关系"
        summaryLabel.font = Theme.Font.footnote
        summaryLabel.textColor = Theme.Color.textSecondary
        summaryLabel.textAlignment = .center
        summaryLabel.numberOfLines = 0

        var lines: [UIView] = [pairRow, summaryLabel]
        if snapshot.friendNum > 0 {
            let slotLabel = UILabel()
            slotLabel.text = "挚友位 \(snapshot.friends.count)/\(snapshot.friendNum)"
            slotLabel.font = Theme.Font.caption
            slotLabel.textColor = Theme.Color.textTertiary
            slotLabel.textAlignment = .center
            lines.append(slotLabel)
        }

        let stack = UIStackView(arrangedSubviews: lines)
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            left.widthAnchor.constraint(equalTo: right.widthAnchor),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18)
        ])

        return card
    }

    private func makeUserTile(userId: String,
                              name: String,
                              avatar: String?,
                              isPlaceholder: Bool) -> UIButton {
        let button = UIButton(type: .custom)
        button.isUserInteractionEnabled = !isPlaceholder

        let imageView = UIImageView()
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 28
        imageView.backgroundColor = Theme.Color.surfaceElevated
        setAvatar(imageView, url: avatar)
        imageView.translatesAutoresizingMaskIntoConstraints = false

        let nameLabel = UILabel()
        nameLabel.text = name
        nameLabel.font = Theme.Font.footnote
        nameLabel.textColor = isPlaceholder ? Theme.Color.textTertiary : Theme.Color.textPrimary
        nameLabel.textAlignment = .center
        nameLabel.numberOfLines = 1
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        button.addSubview(imageView)
        button.addSubview(nameLabel)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: button.topAnchor),
            imageView.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 56),
            imageView.heightAnchor.constraint(equalToConstant: 56),

            nameLabel.topAnchor.constraint(equalTo: imageView.bottomAnchor, constant: 6),
            nameLabel.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 2),
            nameLabel.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -2),
            nameLabel.bottomAnchor.constraint(equalTo: button.bottomAnchor)
        ])

        if !isPlaceholder, !userId.isEmpty {
            button.addAction(UIAction { [weak self] _ in
                self?.openProfile(userId: userId)
            }, for: .touchUpInside)
        }
        return button
    }

    private func makeRelationRow(_ friend: BestFriendRelation) -> UIView {
        let container = UIView()
        container.backgroundColor = Theme.Color.surface
        container.layer.cornerRadius = Theme.Metric.cornerMedium
        container.heightAnchor.constraint(equalToConstant: 62).isActive = true

        let profileButton = UIButton(type: .custom)
        profileButton.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(profileButton)

        let imageView = UIImageView()
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 21
        imageView.backgroundColor = Theme.Color.surfaceElevated
        setAvatar(imageView, url: friend.userAvatar)
        imageView.isUserInteractionEnabled = false
        imageView.translatesAutoresizingMaskIntoConstraints = false
        profileButton.addSubview(imageView)

        let nameLabel = UILabel()
        nameLabel.text = friend.userName
        nameLabel.font = Theme.Font.body
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.isUserInteractionEnabled = false
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        profileButton.addSubview(nameLabel)

        let detailLabel = UILabel()
        detailLabel.text = friend.subtitle
        detailLabel.font = Theme.Font.caption
        detailLabel.textColor = Theme.Color.textTertiary
        detailLabel.numberOfLines = 1
        detailLabel.isUserInteractionEnabled = false
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        profileButton.addSubview(detailLabel)

        let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
        chevron.tintColor = Theme.Color.textTertiary
        chevron.isUserInteractionEnabled = false
        chevron.translatesAutoresizingMaskIntoConstraints = false
        profileButton.addSubview(chevron)

        NSLayoutConstraint.activate([
            profileButton.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            profileButton.topAnchor.constraint(equalTo: container.topAnchor),
            profileButton.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            imageView.leadingAnchor.constraint(equalTo: profileButton.leadingAnchor, constant: 12),
            imageView.centerYAnchor.constraint(equalTo: profileButton.centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 42),
            imageView.heightAnchor.constraint(equalToConstant: 42),

            nameLabel.topAnchor.constraint(equalTo: profileButton.topAnchor, constant: 12),
            nameLabel.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -8),

            detailLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            detailLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            detailLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -8),

            chevron.trailingAnchor.constraint(equalTo: profileButton.trailingAnchor, constant: -10),
            chevron.centerYAnchor.constraint(equalTo: profileButton.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 12),
            chevron.heightAnchor.constraint(equalToConstant: 16)
        ])

        if !friend.userId.isEmpty {
            profileButton.addAction(UIAction { [weak self] _ in
                self?.openProfile(userId: friend.userId)
            }, for: .touchUpInside)
        }

        let giftButton = UIButton(type: .system)
        giftButton.setTitle("送礼", for: .normal)
        giftButton.titleLabel?.font = Theme.Font.caption
        giftButton.setTitleColor(Theme.Color.brand, for: .normal)
        giftButton.layer.borderWidth = 1
        giftButton.layer.borderColor = Theme.Color.brand.cgColor
        giftButton.layer.cornerRadius = 14
        giftButton.translatesAutoresizingMaskIntoConstraints = false
        giftButton.addAction(UIAction { [weak self] _ in
            self?.chooseGiftForFriend(friend)
        }, for: .touchUpInside)
        container.addSubview(giftButton)

        NSLayoutConstraint.activate([
            giftButton.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            giftButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            giftButton.widthAnchor.constraint(equalToConstant: 52),
            giftButton.heightAnchor.constraint(equalToConstant: 28),

            profileButton.trailingAnchor.constraint(equalTo: giftButton.leadingAnchor, constant: -4)
        ])

        return container
    }

    // MARK: - 送挚友礼物

    private func chooseGiftForFriend(_ friend: BestFriendRelation) {
        guard !friend.userId.isEmpty, !friend.relationId.isEmpty else {
            showToast("该挚友缺少关系 ID")
            return
        }
        showLoading("读取礼物")
        Task {
            do {
                let gifts = try await GiftService.fetchGifts()
                await MainActor.run {
                    self.hideLoading()
                    guard !gifts.isEmpty else {
                        self.showToast("暂无可送礼物")
                        return
                    }
                    let alert = UIAlertController(title: "送给 \(friend.userName)",
                                                  message: "选择礼物",
                                                  preferredStyle: .actionSheet)
                    for gift in gifts.prefix(20) {
                        alert.addAction(UIAlertAction(title: "\(gift.name)（\(gift.priceText)）",
                                                      style: .default) { [weak self] _ in
                            self?.confirmBestGift(gift, to: friend)
                        })
                    }
                    alert.addAction(UIAlertAction(title: "取消", style: .cancel))
                    if let popover = alert.popoverPresentationController {
                        popover.sourceView = self.view
                        popover.sourceRect = CGRect(x: self.view.bounds.midX,
                                                    y: self.view.bounds.midY,
                                                    width: 1, height: 1)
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

    private func confirmBestGift(_ gift: GiftItem, to friend: BestFriendRelation) {
        let alert = UIAlertController(title: "赠送挚友礼物",
                                      message: "赠送 1 个「\(gift.name)」给 \(friend.userName)？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: .default) { [weak self] _ in
            self?.sendBestGift(gift, to: friend)
        })
        present(alert, animated: true)
    }

    private func sendBestGift(_ gift: GiftItem, to friend: BestFriendRelation) {
        showLoading("提交中")
        Task {
            do {
                let verifications = try await GiftActivityService.verifyBestGift(
                    goodsId: gift.id,
                    goodsNum: 1,
                    toUserIds: friend.userId
                )
                try await GiftActivityService.bestApply(
                    goodsId: gift.id,
                    goodsNum: 1,
                    toUserId: friend.userId,
                    relationId: friend.relationId,
                    type: 2
                )
                await MainActor.run {
                    self.hideLoading()
                    let existing = verifications.first { $0.applyStatus == 1 }
                    let suffix = existing.map { "（已有关系：\($0.relationName)）" } ?? ""
                    self.showToast("已提交挚友礼物申请\(suffix)")
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func makeSectionTitle(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = Theme.Font.caption
        label.textColor = Theme.Color.textTertiary
        return label
    }

    private func makeEmptyLabel(_ text: String) -> UIView {
        let label = UILabel()
        label.text = text
        label.font = Theme.Font.footnote
        label.textColor = Theme.Color.textTertiary
        label.textAlignment = .center
        let container = UIView()
        container.addSubview(label)
        label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: container.topAnchor, constant: 28),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -28),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])
        return container
    }

    private func setAvatar(_ imageView: UIImageView, url: String?) {
        if let url, !url.isEmpty, let parsed = URL(string: url) {
            imageView.contentMode = .scaleAspectFill
            imageView.setImage(url: parsed)
        } else {
            imageView.contentMode = .scaleAspectFit
            imageView.image = UIImage(systemName: "person.crop.circle.fill")
            imageView.tintColor = Theme.Color.textTertiary
        }
    }

    private func openProfile(userId: String) {
        guard !userId.isEmpty else { return }
        navigationController?.pushViewController(UserProfileViewController(userId: userId), animated: true)
    }
}
