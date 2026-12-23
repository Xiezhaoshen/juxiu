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
            case profileEdit
            case searchFriends
            case social
            case points
            case gifts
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
        .init(title: "积分明细", subtitle: "积分收入 / 支出", action: .points),
        .init(title: "我的礼物", subtitle: "收到的礼物", action: .gifts),
        .init(title: "我的等级", subtitle: "财富 / 魅力", action: .level),
        .init(title: "爵位", subtitle: nil, action: .peerage),
        .init(title: "装扮中心", subtitle: "头像框 / 座驾 / 铭牌", action: .dress),
        .init(title: "我的家族", subtitle: nil, action: .guild),
        .init(title: "邀请好友", subtitle: nil, action: .invite),
        .init(title: "排行榜", subtitle: "贡献 / 财富 / 魅力", action: .ranking),
        .init(title: "资料编辑", subtitle: "昵称 / 签名 / 头像 / 相册", action: .profileEdit),
        .init(title: "搜索好友", subtitle: nil, action: .searchFriends),
        .init(title: "挚友 / 情侣", subtitle: "挚友 / 拍拍 / 我的情侣", action: .social),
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
        // 安卓「我的」页是绿金渐变背景 + 深绿卡片
        let background = Theme.androidBackground()
        background.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(background)
        NSLayoutConstraint.activate([
            background.topAnchor.constraint(equalTo: view.topAnchor),
            background.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            background.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            background.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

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

            // 头像压在 headerCard 上边缘（半径 38），留出 50 避免被导航栏裁掉。
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 50),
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
        headerCard.backgroundColor = UIColor(hex: 0x0C2A1D)
        headerCard.layer.cornerRadius = Theme.Metric.cornerLarge
        // 不裁剪子视图:安卓的头像是压在卡片上边缘上的,裁剪了就看不到外溢部分
        headerCard.clipsToBounds = false

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 38
        avatarView.backgroundColor = UIColor(hex: 0x143526)
        avatarView.layer.borderWidth = 3
        avatarView.layer.borderColor = UIColor.white.cgColor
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
            // 骑在卡片上边缘:安卓就是这种"头像压边"的写法
            avatarView.centerYAnchor.constraint(equalTo: headerCard.topAnchor),
            avatarView.leadingAnchor.constraint(equalTo: headerCard.leadingAnchor, constant: 20),
            avatarView.widthAnchor.constraint(equalToConstant: 76),
            avatarView.heightAnchor.constraint(equalToConstant: 76),

            nameLabel.topAnchor.constraint(equalTo: headerCard.topAnchor, constant: 20),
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

    /// 两张货币卡。
    ///
    /// 安卓是「星币(可充值) / 星钻(可兑换)」并排,各带一个胶囊按钮。
    /// 原来这里是三列纯数字(金币/钻石/积分),既没有按钮,名字也不对。
    ///
    /// 字段对应(待真机数值核对):
    ///   星币 = `integralNum`  —— 充值获得,送礼消耗
    ///   星钻 = `diamondNum`   —— 收礼所得,可兑换提现
    private func buildBalance() {
        balanceStack.axis = .horizontal
        balanceStack.distribution = .fillEqually
        balanceStack.spacing = 10
        balanceStack.backgroundColor = .clear

        balanceStack.addArrangedSubview(
            makeCurrencyCard(title: "星币",
                             icon: "circle.fill",
                             iconColor: UIColor(hex: 0xF5B93A),
                             valueLabel: coinLabel,
                             actionTitle: "充值",
                             action: #selector(rechargeTapped))
        )
        balanceStack.addArrangedSubview(
            makeCurrencyCard(title: "星钻",
                             icon: "diamond.fill",
                             iconColor: UIColor(hex: 0xFF7A45),
                             valueLabel: diamondLabel,
                             actionTitle: "兑换",
                             action: #selector(exchangeTapped))
        )

        contentStack.addArrangedSubview(balanceStack)
    }

    private func makeCurrencyCard(title: String,
                                  icon: String,
                                  iconColor: UIColor,
                                  valueLabel: UILabel,
                                  actionTitle: String,
                                  action: Selector) -> UIView {
        let card = UIView()
        card.backgroundColor = UIColor(hex: 0x0C2A1D)
        card.layer.cornerRadius = 12

        let iconView = UIImageView(image: UIImage(systemName: icon))
        iconView.tintColor = iconColor
        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(iconView)

        let nameLabel = UILabel()
        nameLabel.text = title
        nameLabel.font = Theme.Font.body
        nameLabel.textColor = UIColor(white: 1, alpha: 0.8)
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(nameLabel)

        let button = UIButton(type: .system)
        button.setTitle(actionTitle, for: .normal)
        button.titleLabel?.font = Theme.Font.footnote
        button.setTitleColor(Theme.Color.androidAccent, for: .normal)
        button.backgroundColor = UIColor(white: 1, alpha: 0.08)
        button.layer.cornerRadius = 12
        button.addTarget(self, action: action, for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(button)

        valueLabel.font = UIFont.systemFont(ofSize: 24, weight: .bold)
        valueLabel.textColor = .white
        valueLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(valueLabel)

        NSLayoutConstraint.activate([
            card.heightAnchor.constraint(equalToConstant: 96),

            iconView.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            iconView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            iconView.widthAnchor.constraint(equalToConstant: 20),
            iconView.heightAnchor.constraint(equalToConstant: 20),

            nameLabel.centerYAnchor.constraint(equalTo: iconView.centerYAnchor),
            nameLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 6),

            button.centerYAnchor.constraint(equalTo: iconView.centerYAnchor),
            button.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            button.widthAnchor.constraint(equalToConstant: 52),
            button.heightAnchor.constraint(equalToConstant: 24),

            valueLabel.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 12),
            valueLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            valueLabel.trailingAnchor.constraint(lessThanOrEqualTo: card.trailingAnchor, constant: -12)
        ])
        return card
    }

    @objc private func rechargeTapped() {
        guard #available(iOS 15.0, *) else {
            showToast("当前系统版本不支持内购")
            return
        }
        navigationController?.pushViewController(RechargeViewController(), animated: true)
    }

    @objc private func exchangeTapped() {
        navigationController?.pushViewController(ExchangeViewController(), animated: true)
    }

    private func buildStats() {
        statStack.axis = .horizontal
        statStack.distribution = .fillEqually
        statStack.backgroundColor = UIColor(hex: 0x0C2A1D)
        statStack.layer.cornerRadius = Theme.Metric.cornerLarge
        statStack.isLayoutMarginsRelativeArrangement = true
        statStack.layoutMargins = UIEdgeInsets(top: 14, left: 0, bottom: 14, right: 0)

        statStack.addArrangedSubview(makeColumn(title: "关注",
                                               valueLabel: followingLabel,
                                               action: #selector(followingTapped)))
        statStack.addArrangedSubview(makeColumn(title: "粉丝",
                                               valueLabel: followerLabel,
                                               action: #selector(fansTapped)))
        statStack.addArrangedSubview(makeColumn(title: "访客",
                                               valueLabel: friendLabel,
                                               action: #selector(visitorsTapped)))

        contentStack.addArrangedSubview(statStack)
        contentStack.addArrangedSubview(makeServiceGrid())
        contentStack.addArrangedSubview(makeBadgeRow())
        contentStack.addArrangedSubview(makeMoreServices())
    }

    private func makeColumn(title: String, valueLabel: UILabel, action: Selector) -> UIView {
        let container = UIView()
        container.isUserInteractionEnabled = true
        container.addGestureRecognizer(UITapGestureRecognizer(target: self, action: action))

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
        menuCard.backgroundColor = UIColor(hex: 0x0C2A1D)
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

    /// 「我的服务」。顺序照抄安卓 `MineFragment.commonlyTitle`:
    /// 我的等级 / 贵族爵位 / 我的动态 / 我的装扮 / 主播中心 / 公会广场。
    /// (我的房间/开播记录/我的推广收进主播中心)
    private func makeServiceGrid() -> UIView {
        let card = UIView()
        card.backgroundColor = UIColor(hex: 0x0C2A1D)
        card.layer.cornerRadius = 12

        let title = UILabel()
        title.text = "我的服务"
        title.font = UIFont.systemFont(ofSize: 17, weight: .bold)
        title.textColor = .white
        title.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(title)

        let entries: [(String, String, UInt32)] = [
            ("我的等级", "crown.fill", 0x3B3F8F),
            ("贵族爵位", "crown", 0x8F2B4A),
            ("我的动态", "star.fill", 0x8A6A22),
            ("我的装扮", "sparkles", 0x8F2B3A),
            ("主播中心", "video.circle.fill", 0x1F6B4A),
            ("公会广场", "person.2.fill", 0x2B3F8F)
        ]

        var rows: [UIStackView] = []
        for rowStart in stride(from: 0, to: entries.count, by: 4) {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.distribution = .fillEqually
            rowStack.alignment = .top
            for index in rowStart..<min(rowStart + 4, entries.count) {
                rowStack.addArrangedSubview(makeServiceItem(entries[index], tag: index))
            }
            rows.append(rowStack)
        }

        let column = UIStackView(arrangedSubviews: rows)
        column.axis = .vertical
        column.spacing = 16
        column.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(column)

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            title.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),

            column.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 16),
            column.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 8),
            column.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
            column.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18)
        ])
        return card
    }

    private func makeServiceItem(_ entry: (String, String, UInt32), tag: Int) -> UIView {
        let container = UIView()

        let tapButton = UIButton(type: .custom)
        tapButton.tag = tag
        tapButton.addTarget(self, action: #selector(serviceItemTapped(_:)), for: .touchUpInside)
        tapButton.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(tapButton)

        let circle = UIView()
        circle.backgroundColor = UIColor(hex: entry.2)
        circle.layer.cornerRadius = 22
        circle.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(circle)

        let icon = UIImageView(image: UIImage(systemName: entry.1))
        icon.tintColor = .white
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        circle.addSubview(icon)

        let label = UILabel()
        label.text = entry.0
        label.font = Theme.Font.footnote
        label.textColor = UIColor(white: 1, alpha: 0.85)
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)

        NSLayoutConstraint.activate([
            circle.topAnchor.constraint(equalTo: container.topAnchor),
            circle.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            circle.widthAnchor.constraint(equalToConstant: 44),
            circle.heightAnchor.constraint(equalToConstant: 44),

            icon.centerXAnchor.constraint(equalTo: circle.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: circle.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 22),
            icon.heightAnchor.constraint(equalToConstant: 22),

            label.topAnchor.constraint(equalTo: circle.bottomAnchor, constant: 6),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 2),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -2),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            tapButton.topAnchor.constraint(equalTo: container.topAnchor),
            tapButton.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            tapButton.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            tapButton.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }

    /// 我的服务八宫格。顺序照抄安卓:
    @objc private func serviceItemTapped(_ sender: UIButton) {
        switch sender.tag {
        case 0:
            navigationController?.pushViewController(LevelViewController(), animated: true)
        case 1:
            navigationController?.pushViewController(PeerageViewController(), animated: true)
        case 2:
            guard AuthManager.shared.isLoggedIn else {
                showToast("请先登录")
                return
            }
            navigationController?.pushViewController(
                SquareViewController(userId: "", showsFeedTabs: false, showsCompose: true),
                animated: true
            )
        case 3:
            navigationController?.pushViewController(DressViewController(), animated: true)
        case 4:
            guard AuthManager.shared.isLoggedIn else {
                showToast("请先登录")
                return
            }
            // 安卓在入口处校验已加入公会(union_id 非空)才让进主播中心。
            guard let union = snapshot?.unionName, !union.isEmpty else {
                showToast("请先加入公会，才能进入主播中心")
                return
            }
            navigationController?.pushViewController(AnchorCenterViewController(), animated: true)
        case 5:
            navigationController?.pushViewController(GuildListViewController(), animated: true)
        default:
            break
        }
    }

    /// 徽章行:财富等级 / 魅力等级 / 家族 / 靓号+复制。
    ///
    /// 安卓是图片徽章;后端目前只给 `wealthId` / `charmId` / `unionName` 这类
    /// 标识,没有对应的徽章图,所以先用文字胶囊代替 —— 不编造图片。
    private func makeBadgeRow() -> UIView {
        // 没有任何徽章也没有靓号时整块不占位,避免出现一条空卡
        let snapshot0 = self.snapshot
        let hasBadge = [snapshot0?.wealthLevel, snapshot0?.charmLevel, snapshot0?.unionName]
            .compactMap { $0 }.contains { !$0.isEmpty }
        let showId0 = (snapshot0?.showId ?? snapshot0?.showIdText ?? "")
        if !hasBadge && showId0.isEmpty {
            let hidden = UIView()
            hidden.isHidden = true
            return hidden
        }

        let card = UIView()
        card.backgroundColor = UIColor(hex: 0x0C2A1D)
        card.layer.cornerRadius = 12

        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 8
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(row)

        let snapshot = snapshot0
        if let wealth = snapshot?.wealthLevel, !wealth.isEmpty {
            row.addArrangedSubview(makeBadge("财富 " + wealth, color: UIColor(hex: 0xE0A340)))
        }
        if let charm = snapshot?.charmLevel, !charm.isEmpty {
            row.addArrangedSubview(makeBadge("魅力 " + charm, color: UIColor(hex: 0x4AA8FF)))
        }
        if let union = snapshot?.unionName, !union.isEmpty {
            row.addArrangedSubview(makeBadge(union, color: UIColor(hex: 0x39C77A)))
        }

        if !showId0.isEmpty {
            let label = UILabel()
            label.text = "靓号: " + showId0
            label.font = Theme.Font.footnote
            label.textColor = UIColor(white: 1, alpha: 0.75)
            label.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(label)

            let copy = UIButton(type: .system)
            copy.setImage(UIImage(systemName: "doc.on.doc"), for: .normal)
            copy.tintColor = UIColor(white: 1, alpha: 0.6)
            copy.translatesAutoresizingMaskIntoConstraints = false
            copy.addTarget(self, action: #selector(copyShowId), for: .touchUpInside)
            card.addSubview(copy)

            NSLayoutConstraint.activate([
                row.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
                row.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),

                label.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
                label.topAnchor.constraint(equalTo: row.bottomAnchor, constant: 10),
                label.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),

                copy.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 6),
                copy.centerYAnchor.constraint(equalTo: label.centerYAnchor),
                copy.widthAnchor.constraint(equalToConstant: 18),
                copy.heightAnchor.constraint(equalToConstant: 18)
            ])
        } else {
            NSLayoutConstraint.activate([
                row.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
                row.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
                row.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12)
            ])
        }
        return card
    }

    private func makeBadge(_ text: String, color: UIColor) -> UIView {
        let label = UILabel()
        label.text = " " + text + " "
        label.font = Theme.Font.caption
        label.textColor = .white
        label.backgroundColor = color.withAlphaComponent(0.28)
        label.layer.cornerRadius = 8
        label.layer.masksToBounds = true
        label.heightAnchor.constraint(equalToConstant: 20).isActive = true
        return label
    }

    @objc private func copyShowId() {
        let showId = self.snapshot?.showId ?? self.snapshot?.showIdText ?? ""
        guard !showId.isEmpty else { return }
        UIPasteboard.general.string = showId
        showToast("靓号已复制")
    }

    /// 「更多服务」列表。顺序照抄安卓:认证中心 / 在线客服 / 意见反馈。
    private func makeMoreServices() -> UIView {
        let card = UIView()
        card.backgroundColor = UIColor(hex: 0x0C2A1D)
        card.layer.cornerRadius = 12

        let title = UILabel()
        title.text = "更多服务"
        title.font = UIFont.systemFont(ofSize: 17, weight: .bold)
        title.textColor = .white
        title.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(title)

        let rows = UIStackView()
        rows.axis = .vertical
        rows.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(rows)

        let entries: [(String, String, Selector)] = [
            ("认证中心", "checkmark.seal", #selector(openCertification)),
            ("在线客服", "headphones", #selector(openCustomerService)),
            ("常见问题", "questionmark.circle", #selector(openCommonProblems)),
            ("意见反馈", "square.and.pencil", #selector(openFeedback)),
            ("平台教学", "play.rectangle.on.rectangle", #selector(openPlatformTeaching)),
            ("礼物活动", "gift", #selector(openGiftActivity)),
            ("游戏扩展", "gamecontroller", #selector(openGameExtras))
        ]
        for entry in entries {
            rows.addArrangedSubview(makeServiceRow(title: entry.0, icon: entry.1, action: entry.2))
        }

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            title.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),

            rows.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 12),
            rows.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            rows.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -8)
        ])
        return card
    }

    private func makeServiceRow(title: String, icon: String, action: Selector) -> UIButton {
        let container = UIButton(type: .custom)
        container.heightAnchor.constraint(equalToConstant: 52).isActive = true
        container.addTarget(self, action: action, for: .touchUpInside)

        let iconView = UIImageView(image: UIImage(systemName: icon))
        iconView.tintColor = UIColor(white: 1, alpha: 0.8)
        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(iconView)

        let label = UILabel()
        label.text = title
        label.font = Theme.Font.body
        label.textColor = .white
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)

        let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
        chevron.tintColor = UIColor(white: 1, alpha: 0.35)
        chevron.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(chevron)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            iconView.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 20),
            iconView.heightAnchor.constraint(equalToConstant: 20),

            label.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            label.centerYAnchor.constraint(equalTo: container.centerYAnchor),

            chevron.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            chevron.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 12),
            chevron.heightAnchor.constraint(equalToConstant: 16)
        ])
        return container
    }

    @objc private func openCertification() {
        navigationController?.pushViewController(CertificationViewController(), animated: true)
    }

    @objc private func openGiftActivity() {
        let controller = GiftActivityViewController()
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func openGameExtras() {
        let controller = GameExtrasViewController()
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func openCustomerService() {
        navigationController?.pushViewController(CustomerServiceViewController(), animated: true)
    }

    @objc private func openCommonProblems() {
        navigationController?.pushViewController(CommonProblemViewController(), animated: true)
    }

    @objc private func openFeedback() {
        navigationController?.pushViewController(FeedbackViewController(), animated: true)
    }

    @objc private func openPlatformTeaching() {
        navigationController?.pushViewController(PlatformTeachingViewController(), animated: true)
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
        friendLabel.text = ProfileSnapshot.formatCount(snapshot.visitorCount)
    }

    // MARK: - Actions

    @objc private func followingTapped() {
        openAttentionList(.following)
    }

    @objc private func fansTapped() {
        openAttentionList(.fans)
    }

    private func openAttentionList(_ mode: SocialAttentionMode) {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let myself = snapshot?.userId ?? TokenStore.shared.userId ?? ""
        guard !myself.isEmpty else {
            showToast("用户信息尚未加载")
            return
        }
        navigationController?.pushViewController(
            MyAttentionViewController(mode: mode, ownerUserId: myself),
            animated: true
        )
    }

    @objc private func visitorsTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        navigationController?.pushViewController(MyVisitorViewController(), animated: true)
    }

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

        case .points:
            guard AuthManager.shared.isLoggedIn else {
                showToast("请先登录")
                return
            }
            navigationController?.pushViewController(PointDetailsViewController(), animated: true)

        case .gifts:
            guard AuthManager.shared.isLoggedIn else {
                showToast("请先登录")
                return
            }
            navigationController?.pushViewController(MyGiftsViewController(), animated: true)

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
            guard AuthManager.shared.isLoggedIn else {
                showToast("请先登录")
                return
            }
            navigationController?.pushViewController(InviteCenterViewController(), animated: true)

        case .profileEdit:
            guard AuthManager.shared.isLoggedIn else {
                showToast("请先登录")
                return
            }
            navigationController?.pushViewController(ProfileEditViewController(), animated: true)

        case .searchFriends:
            guard AuthManager.shared.isLoggedIn else {
                showToast("请先登录")
                return
            }
            navigationController?.pushViewController(SearchFriendsViewController(), animated: true)

        case .social:
            guard AuthManager.shared.isLoggedIn else {
                showToast("请先登录")
                return
            }
            let myself = snapshot?.userId ?? TokenStore.shared.userId ?? ""
            guard !myself.isEmpty else {
                showToast("用户信息尚未加载")
                return
            }
            navigationController?.pushViewController(UserFriendViewController(userId: myself), animated: true)
        }
    }
}
