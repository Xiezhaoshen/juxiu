import UIKit

/// 个人中心。
///
/// 之前「我的」Tab 直接挂的是钱包页,那是个临时安排 ——
/// 钱包只是个人中心里的一个入口,不应该是顶层 Tab。
final class ProfileViewController: BaseViewController {

    private struct MenuItem {
        let title: String
        let subtitle: String?
        let action: Action

        enum Action {
            case wallet
            case bill
            case level
            case peerage
            case dress
            case guild
            case invite
            case ranking
            case settings
            case about
        }
    }

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let refreshControl = UIRefreshControl()

    private let headerCard = UIView()
    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let idLabel = UILabel()
    private let badgeLabel = UILabel()
    private let signatureLabel = UILabel()
    private let loginButton = UIButton(type: .system)

    private let balanceStack = UIStackView()
    private let coinLabel = UILabel()
    private let diamondLabel = UILabel()
    private let pointLabel = UILabel()

    private let statStack = UIStackView()
    private let followingLabel = UILabel()
    private let followerLabel = UILabel()
    private let friendLabel = UILabel()

    private var snapshot: ProfileSnapshot?

    private let menuItems: [MenuItem] = [
        .init(title: "我的钱包", subtitle: "充值 / 提现", action: .wallet),
        .init(title: "账单", subtitle: "金币 · 星钻 · 充值", action: .bill),
        .init(title: "我的等级", subtitle: "财富 / 魅力", action: .level),
        .init(title: "爵位", subtitle: nil, action: .peerage),
        .init(title: "装扮中心", subtitle: "头像框 / 座驾 / 铭牌", action: .dress),
        .init(title: "我的家族", subtitle: nil, action: .guild),
        .init(title: "邀请好友", subtitle: nil, action: .invite),
        .init(title: "排行榜", subtitle: "贡献 / 财富 / 魅力", action: .ranking),
        .init(title: "设置", subtitle: nil, action: .settings),
        .init(title: "关于", subtitle: "版本 \(AppConfig.version)", action: .about)
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "我的"
        setupUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        Task { await load() }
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
            // 贴 safeArea 底部，而不是 view 底部。
            // 贴 view 底部的话，最后一行（设置）会被 iOS 26 的悬浮 TabBar 盖住。
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor,
                                                  constant: Theme.Metric.horizontalInset),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor,
                                                   constant: -Theme.Metric.horizontalInset)
        ])

        buildHeader()
        buildBalance()
        buildStats()
        buildMenu()
    }

    private func buildHeader() {
        headerCard.backgroundColor = Theme.Color.surface
        headerCard.layer.cornerRadius = Theme.Metric.cornerLarge

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 32
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        headerCard.addSubview(avatarView)

        nameLabel.font = Theme.Font.headline
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.text = "未登录"
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        headerCard.addSubview(nameLabel)

        idLabel.font = Theme.Font.caption
        idLabel.textColor = Theme.Color.textTertiary
        idLabel.translatesAutoresizingMaskIntoConstraints = false
        headerCard.addSubview(idLabel)

        badgeLabel.font = UIFont.systemFont(ofSize: 10, weight: .medium)
        badgeLabel.textColor = .white
        badgeLabel.textAlignment = .center
        badgeLabel.layer.cornerRadius = 8
        badgeLabel.layer.masksToBounds = true
        badgeLabel.isHidden = true
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        headerCard.addSubview(badgeLabel)

        signatureLabel.font = Theme.Font.caption
        signatureLabel.textColor = Theme.Color.textSecondary
        signatureLabel.numberOfLines = 2
        signatureLabel.translatesAutoresizingMaskIntoConstraints = false
        headerCard.addSubview(signatureLabel)

        loginButton.setTitle("登录 / 注册", for: .normal)
        loginButton.titleLabel?.font = Theme.Font.footnote
        loginButton.setTitleColor(.white, for: .normal)
        loginButton.backgroundColor = Theme.Color.brand
        loginButton.layer.cornerRadius = 15
        loginButton.addTarget(self, action: #selector(loginTapped), for: .touchUpInside)
        loginButton.translatesAutoresizingMaskIntoConstraints = false
        headerCard.addSubview(loginButton)

        NSLayoutConstraint.activate([
            avatarView.topAnchor.constraint(equalTo: headerCard.topAnchor, constant: 20),
            avatarView.leadingAnchor.constraint(equalTo: headerCard.leadingAnchor, constant: 20),
            avatarView.widthAnchor.constraint(equalToConstant: 64),
            avatarView.heightAnchor.constraint(equalToConstant: 64),

            nameLabel.topAnchor.constraint(equalTo: avatarView.topAnchor, constant: 4),
            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 14),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: loginButton.leadingAnchor, constant: -8),

            idLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            idLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),

            badgeLabel.leadingAnchor.constraint(equalTo: idLabel.trailingAnchor, constant: 6),
            badgeLabel.centerYAnchor.constraint(equalTo: idLabel.centerYAnchor),
            badgeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 28),
            badgeLabel.heightAnchor.constraint(equalToConstant: 16),

            loginButton.trailingAnchor.constraint(equalTo: headerCard.trailingAnchor, constant: -20),
            loginButton.centerYAnchor.constraint(equalTo: avatarView.centerYAnchor),
            loginButton.widthAnchor.constraint(equalToConstant: 88),
            loginButton.heightAnchor.constraint(equalToConstant: 30),

            signatureLabel.topAnchor.constraint(equalTo: avatarView.bottomAnchor, constant: 12),
            signatureLabel.leadingAnchor.constraint(equalTo: headerCard.leadingAnchor, constant: 20),
            signatureLabel.trailingAnchor.constraint(equalTo: headerCard.trailingAnchor, constant: -20),
            signatureLabel.bottomAnchor.constraint(equalTo: headerCard.bottomAnchor, constant: -16)
        ])

        contentStack.addArrangedSubview(headerCard)
    }

    private func buildBalance() {
        balanceStack.axis = .horizontal
        balanceStack.distribution = .fillEqually
        balanceStack.backgroundColor = Theme.Color.surface
        balanceStack.layer.cornerRadius = Theme.Metric.cornerLarge
        balanceStack.isLayoutMarginsRelativeArrangement = true
        balanceStack.layoutMargins = UIEdgeInsets(top: 14, left: 0, bottom: 14, right: 0)

        balanceStack.addArrangedSubview(makeColumn(title: "金币", valueLabel: coinLabel))
        balanceStack.addArrangedSubview(makeColumn(title: "钻石", valueLabel: diamondLabel))
        balanceStack.addArrangedSubview(makeColumn(title: "积分", valueLabel: pointLabel))

        contentStack.addArrangedSubview(balanceStack)
    }

    private func buildStats() {
        statStack.axis = .horizontal
        statStack.distribution = .fillEqually
        statStack.backgroundColor = Theme.Color.surface
        statStack.layer.cornerRadius = Theme.Metric.cornerLarge
        statStack.isLayoutMarginsRelativeArrangement = true
        statStack.layoutMargins = UIEdgeInsets(top: 14, left: 0, bottom: 14, right: 0)

        statStack.addArrangedSubview(makeColumn(title: "关注", valueLabel: followingLabel))
        statStack.addArrangedSubview(makeColumn(title: "粉丝", valueLabel: followerLabel))
        statStack.addArrangedSubview(makeColumn(title: "好友", valueLabel: friendLabel))

        contentStack.addArrangedSubview(statStack)
    }

    private func makeColumn(title: String, valueLabel: UILabel) -> UIView {
        let container = UIView()

        valueLabel.text = "—"
        valueLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 17, weight: .semibold)
        valueLabel.textColor = Theme.Color.textPrimary
        valueLabel.textAlignment = .center
        valueLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(valueLabel)

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = Theme.Font.caption
        titleLabel.textColor = Theme.Color.textTertiary
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(titleLabel)

        NSLayoutConstraint.activate([
            valueLabel.topAnchor.constraint(equalTo: container.topAnchor),
            valueLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            titleLabel.topAnchor.constraint(equalTo: valueLabel.bottomAnchor, constant: 4),
            titleLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            titleLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        return container
    }

    private func buildMenu() {
        let menuCard = UIView()
        menuCard.backgroundColor = Theme.Color.surface
        menuCard.layer.cornerRadius = Theme.Metric.cornerLarge

        let stack = UIStackView()
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        menuCard.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: menuCard.topAnchor, constant: 4),
            stack.leadingAnchor.constraint(equalTo: menuCard.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: menuCard.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: menuCard.bottomAnchor, constant: -4)
        ])

        for (index, item) in menuItems.enumerated() {
            let row = makeMenuRow(item)
            row.tag = index
            stack.addArrangedSubview(row)

            if index < menuItems.count - 1 {
                let line = UIView()
                line.backgroundColor = Theme.Color.separator
                line.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
                let wrapper = UIView()
                wrapper.addSubview(line)
                line.translatesAutoresizingMaskIntoConstraints = false
                NSLayoutConstraint.activate([
                    line.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 16),
                    line.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor),
                    line.topAnchor.constraint(equalTo: wrapper.topAnchor),
                    line.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor)
                ])
                stack.addArrangedSubview(wrapper)
            }
        }

        contentStack.addArrangedSubview(menuCard)
    }

    private func makeMenuRow(_ item: MenuItem) -> UIButton {
        let button = UIButton(type: .system)
        button.heightAnchor.constraint(equalToConstant: 52).isActive = true
        button.addTarget(self, action: #selector(menuTapped(_:)), for: .touchUpInside)

        let title = UILabel()
        title.text = item.title
        title.font = Theme.Font.body
        title.textColor = Theme.Color.textPrimary
        title.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(title)

        let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
        chevron.tintColor = Theme.Color.textTertiary
        chevron.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(chevron)

        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 16),
            title.centerYAnchor.constraint(equalTo: button.centerYAnchor),

            chevron.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -16),
            chevron.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 12)
        ])

        if let subtitle = item.subtitle {
            let sub = UILabel()
            sub.text = subtitle
            sub.font = Theme.Font.caption
            sub.textColor = Theme.Color.textTertiary
            sub.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(sub)
            NSLayoutConstraint.activate([
                sub.trailingAnchor.constraint(equalTo: chevron.leadingAnchor, constant: -8),
                sub.centerYAnchor.constraint(equalTo: button.centerYAnchor)
            ])
        }

        return button
    }

    // MARK: - 数据

    private func load() async {
        let loggedIn = AuthManager.shared.isLoggedIn
        loginButton.isHidden = loggedIn

        guard loggedIn else {
            await MainActor.run { render(nil) }
            return
        }

        do {
            let raw = try await APIClient.shared.request(
                Endpoint(path: API.Account.userCenter, method: .get),
                as: JSONObject.self
            )
            let snapshot = ProfileSnapshot(raw)
            await MainActor.run {
                self.snapshot = snapshot
                render(snapshot)
            }
        } catch {
            await MainActor.run {
                refreshControl.endRefreshing()
                showError(error)
            }
        }
    }

    private func render(_ snapshot: ProfileSnapshot?) {
        refreshControl.endRefreshing()

        guard let snapshot else {
            nameLabel.text = "未登录"
            idLabel.text = "登录后可查看资料与余额"
            avatarView.image = nil
            badgeLabel.isHidden = true
            signatureLabel.text = nil
            [coinLabel, diamondLabel, pointLabel].forEach { $0.text = "—" }
            [followingLabel, followerLabel, friendLabel].forEach { $0.text = "—" }
            return
        }

        nameLabel.text = snapshot.displayNickname
        idLabel.text = snapshot.showIdText
        avatarView.setImage(url: snapshot.avatar.flatMap(URL.init(string:)))
        signatureLabel.text = snapshot.signature

        if let sex = snapshot.sexText {
            badgeLabel.isHidden = false
            badgeLabel.text = " \(sex) "
            badgeLabel.backgroundColor = snapshot.sex == 2 ? Theme.Color.live : Theme.Color.brand
        } else {
            badgeLabel.isHidden = true
        }

        coinLabel.text = ProfileSnapshot.formatBalance(snapshot.coin)
        diamondLabel.text = ProfileSnapshot.formatBalance(snapshot.diamond)
        pointLabel.text = ProfileSnapshot.formatBalance(snapshot.point)

        followingLabel.text = ProfileSnapshot.formatCount(snapshot.followingCount)
        followerLabel.text = ProfileSnapshot.formatCount(snapshot.followerCount)
        friendLabel.text = ProfileSnapshot.formatCount(snapshot.friendCount)
    }

    // MARK: - Actions

    @objc private func pullToRefresh() {
        Task { await load() }
    }

    @objc private func loginTapped() {
        let login = UINavigationController(rootViewController: LoginViewController())
        login.modalPresentationStyle = .fullScreen
        present(login, animated: true)
    }

    @objc private func menuTapped(_ sender: UIButton) {
        guard menuItems.indices.contains(sender.tag) else { return }
        let item = menuItems[sender.tag]

        switch item.action {
        case .wallet:
            navigationController?.pushViewController(WalletViewController(), animated: true)

        case .bill:
            navigationController?.pushViewController(BillListViewController(), animated: true)

        case .settings:
            navigationController?.pushViewController(SettingsViewController(), animated: true)

        case .guild:
            navigationController?.pushViewController(GuildListViewController(), animated: true)

        case .level:
            navigationController?.pushViewController(LevelViewController(), animated: true)

        case .peerage:
            navigationController?.pushViewController(PeerageViewController(), animated: true)

        case .dress:
            navigationController?.pushViewController(DressViewController(), animated: true)

        case .about:
            let alert = UIAlertController(
                title: "炬秀直播",
                message: "版本 \(AppConfig.version)(\(AppConfig.build))\n\(AppConfig.apiHost)",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "好", style: .default))
            present(alert, animated: true)

        case .ranking:
            navigationController?.pushViewController(RankingViewController(), animated: true)

        case .invite:
            // 邀请好友页面排在后面做,先给出明确反馈而不是静默失败
            showToast("\(item.title) 即将上线")
        }
    }
}
