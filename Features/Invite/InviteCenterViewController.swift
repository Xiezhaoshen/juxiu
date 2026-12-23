import UIKit

/// 推广中心。对应安卓 `InviteCenterActivity`:
/// 头部邀请码/统计 + 「我的邀请 / 账单明细」两个 tab,每页支持今日/累计切换。
final class InviteCenterViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let headerCard = UIView()
    private let avatarView = UIImageView()
    private let nicknameLabel = UILabel()
    private let inviteCodeButton = UIButton(type: .system)
    private let statsStack = UIStackView()
    private let totalInviteLabel = UILabel()
    private let todayInviteLabel = UILabel()
    private let totalIncomeLabel = UILabel()
    private let todayIncomeLabel = UILabel()

    private let tabControl = UISegmentedControl(items: InviteTab.allCases.map(\.title))
    private let timeControl = UISegmentedControl(items: [InviteTimeType.total.title, InviteTimeType.today.title])
    private let tableView = UITableView(frame: .zero, style: .plain)
    private var tableHeightConstraint: NSLayoutConstraint!
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var account: InviteAccount?
    private var selectedTab: InviteTab = .users
    private var timeType: InviteTimeType = .total
    private var rows: [InviteRecordRow] = []
    private var page = 1
    private let pageSize = 10
    private var total = 0
    private var hasMore = false
    private var isLoading = false
    private var requestId = 0
    private var headerLoaded = false

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "推广中心"
        // 三个文字按钮并排会把标题挤成一串(模拟器截图里已复现),
        // 收进「更多」菜单,标题保持居中。
        let bindAction = UIAction(title: "绑定邀请人") { [weak self] _ in
            self?.bindInviterTapped()
        }
        let earningsAction = UIAction(title: "收益") { [weak self] _ in
            self?.earningsTapped()
        }
        let ruleAction = UIAction(title: "规则") { [weak self] _ in
            self?.ruleTapped()
        }
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "更多",
            image: nil,
            primaryAction: nil,
            menu: UIMenu(children: [bindAction, earningsAction, ruleAction])
        )
        setupUI()
        loadHeader(showLoader: true)
        loadList(reset: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if headerLoaded { loadHeader(showLoader: false) }
    }

    // MARK: - UI

    private func setupUI() {
        scrollView.keyboardDismissMode = .onDrag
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
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16)
        ])

        buildHeader()
        contentStack.addArrangedSubview(headerCard)

        let shareButton = UIButton(type: .system)
        shareButton.setTitle("邀请好友", for: .normal)
        shareButton.titleLabel?.font = Theme.Font.title
        shareButton.setTitleColor(.white, for: .normal)
        shareButton.backgroundColor = Theme.Color.brand
        shareButton.layer.cornerRadius = 24
        shareButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        shareButton.addTarget(self, action: #selector(shareTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(shareButton)

        tabControl.selectedSegmentIndex = 0
        tabControl.selectedSegmentTintColor = Theme.Color.brand
        tabControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        tabControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        tabControl.addTarget(self, action: #selector(tabChanged), for: .valueChanged)
        tabControl.heightAnchor.constraint(equalToConstant: 32).isActive = true
        contentStack.addArrangedSubview(tabControl)

        timeControl.selectedSegmentIndex = 0
        timeControl.selectedSegmentTintColor = Theme.Color.surfaceElevated
        timeControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textPrimary], for: .selected)
        timeControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        timeControl.addTarget(self, action: #selector(timeChanged), for: .valueChanged)
        timeControl.heightAnchor.constraint(equalToConstant: 28).isActive = true
        contentStack.addArrangedSubview(timeControl)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 80
        tableView.dataSource = self
        tableView.delegate = self
        tableView.isScrollEnabled = false
        tableView.register(InviteRecordCell.self, forCellReuseIdentifier: InviteRecordCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(tableView)
        tableHeightConstraint = tableView.heightAnchor.constraint(equalToConstant: 0)
        tableHeightConstraint.isActive = true

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        contentStack.addArrangedSubview(emptyLabel)

        updateTableHeight()
    }

    private func buildHeader() {
        headerCard.backgroundColor = Theme.Color.surface
        headerCard.layer.cornerRadius = Theme.Metric.cornerLarge

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 24
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false

        nicknameLabel.font = Theme.Font.bodyMedium
        nicknameLabel.textColor = Theme.Color.textPrimary
        nicknameLabel.text = "—"

        inviteCodeButton.titleLabel?.font = Theme.Font.footnote
        inviteCodeButton.setTitleColor(Theme.Color.androidAccent, for: .normal)
        inviteCodeButton.contentHorizontalAlignment = .left
        inviteCodeButton.setTitle("邀请码: —", for: .normal)
        inviteCodeButton.addTarget(self, action: #selector(copyCode), for: .touchUpInside)

        let nameStack = UIStackView(arrangedSubviews: [nicknameLabel, inviteCodeButton])
        nameStack.axis = .vertical
        nameStack.spacing = 4
        nameStack.alignment = .leading

        let topRow = UIStackView(arrangedSubviews: [avatarView, nameStack])
        topRow.axis = .horizontal
        topRow.spacing = 12
        topRow.alignment = .center

        statsStack.axis = .horizontal
        statsStack.distribution = .fillEqually
        statsStack.addArrangedSubview(makeStat(title: "累计邀请", valueLabel: totalInviteLabel))
        statsStack.addArrangedSubview(makeStat(title: "今日邀请", valueLabel: todayInviteLabel))
        statsStack.addArrangedSubview(makeStat(title: "累计收益", valueLabel: totalIncomeLabel))
        statsStack.addArrangedSubview(makeStat(title: "今日收益", valueLabel: todayIncomeLabel))

        let rootStack = UIStackView(arrangedSubviews: [topRow, statsStack])
        rootStack.axis = .vertical
        rootStack.spacing = 16
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        headerCard.addSubview(rootStack)

        NSLayoutConstraint.activate([
            avatarView.widthAnchor.constraint(equalToConstant: 48),
            avatarView.heightAnchor.constraint(equalToConstant: 48),

            rootStack.topAnchor.constraint(equalTo: headerCard.topAnchor, constant: 16),
            rootStack.leadingAnchor.constraint(equalTo: headerCard.leadingAnchor, constant: 16),
            rootStack.trailingAnchor.constraint(equalTo: headerCard.trailingAnchor, constant: -16),
            rootStack.bottomAnchor.constraint(equalTo: headerCard.bottomAnchor, constant: -16)
        ])
    }

    private func makeStat(title: String, valueLabel: UILabel) -> UIView {
        let container = UIView()
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = Theme.Font.caption
        titleLabel.textColor = Theme.Color.textSecondary
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        valueLabel.text = "—"
        valueLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        valueLabel.textColor = Theme.Color.textPrimary
        valueLabel.textAlignment = .center
        valueLabel.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(titleLabel)
        container.addSubview(valueLabel)
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: container.topAnchor),
            titleLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            valueLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            valueLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            valueLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }

    private func updateTableHeight() {
        tableHeightConstraint?.constant = rows.isEmpty ? 0 : CGFloat(rows.count) * 80
    }

    // MARK: - 数据

    private func loadHeader(showLoader: Bool) {
        guard AuthManager.shared.isLoggedIn else { return }
        if showLoader { showLoading("加载中") }
        Task {
            do {
                let account = try await InviteService.fetchAccount()
                await MainActor.run {
                    if showLoader { self.hideLoading() }
                    self.account = account
                    self.headerLoaded = true
                    self.renderHeader()
                    if showLoader { self.loadList(reset: true) }
                }
            } catch {
                await MainActor.run {
                    if showLoader {
                        self.hideLoading()
                        self.showError(error)
                        self.headerLoaded = true
                    }
                    self.renderHeader()
                }
            }
        }
    }

    private func renderHeader() {
        guard let account else {
            nicknameLabel.text = "未加入公会"
            inviteCodeButton.setTitle("邀请码: —", for: .normal)
            totalInviteLabel.text = "—"
            todayInviteLabel.text = "—"
            totalIncomeLabel.text = "—"
            todayIncomeLabel.text = "—"
            return
        }
        nicknameLabel.text = account.nickname
        avatarView.setImage(url: account.avatar.flatMap(URL.init(string:)))
        inviteCodeButton.setTitle("邀请码: \(account.inviteCode.isEmpty ? "—" : account.inviteCode)", for: .normal)
        totalInviteLabel.text = InviteFormatter.count(account.inviteNum)
        todayInviteLabel.text = InviteFormatter.count(account.dayInviteNum)
        totalIncomeLabel.text = InviteFormatter.money(account.inviteMoney)
        todayIncomeLabel.text = InviteFormatter.money(account.dayInviteMoney)
    }

    @objc private func tabChanged() {
        guard InviteTab.allCases.indices.contains(tabControl.selectedSegmentIndex) else { return }
        selectedTab = InviteTab.allCases[tabControl.selectedSegmentIndex]
        loadList(reset: true)
    }

    @objc private func timeChanged() {
        let types: [InviteTimeType] = [.total, .today]
        guard types.indices.contains(timeControl.selectedSegmentIndex) else { return }
        timeType = types[timeControl.selectedSegmentIndex]
        loadList(reset: true)
    }

    @objc private func pullToRefresh() {
        loadHeader(showLoader: false)
        loadList(reset: true)
    }

    private func loadList(reset: Bool) {
        guard AuthManager.shared.isLoggedIn else { return }
        if !reset, (isLoading || !hasMore) { return }
        if reset {
            requestId += 1
            page = 1
            rows = []
            total = 0
            hasMore = false
            tableView.reloadData()
            updateTableHeight()
        }
        let currentId = requestId
        let targetPage = reset ? 1 : page + 1
        let currentTab = selectedTab
        let currentTime = timeType
        isLoading = true
        updateEmptyState()

        Task {
            do {
                let result: (items: [InviteRecordRow], total: Int)
                switch currentTab {
                case .users:
                    let page = try await InviteService.fetchUsers(type: currentTime,
                                                                  page: targetPage,
                                                                  pageSize: pageSize)
                    result = (page.items.map(\.recordRow), page.total)
                case .income:
                    let page = try await InviteService.fetchIncome(type: currentTime,
                                                                   page: targetPage,
                                                                   pageSize: pageSize)
                    result = (page.items.map(\.recordRow), page.total)
                }
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    if reset {
                        self.rows = result.items
                        self.page = 1
                    } else {
                        self.rows.append(contentsOf: result.items)
                        self.page = targetPage
                    }
                    self.total = result.total
                    self.hasMore = result.items.count >= self.pageSize
                        && (result.total == 0 || self.rows.count < result.total)
                    self.tableView.reloadData()
                    self.updateTableHeight()
                    self.updateEmptyState()
                }
            } catch {
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.updateEmptyState()
                    self.showError(error)
                }
            }
        }
    }

    private func updateEmptyState() {
        if rows.isEmpty {
            emptyLabel.text = isLoading ? "加载中…" : (selectedTab == .users ? "还没有邀请记录" : "还没有账单明细")
            emptyLabel.isHidden = false
        } else {
            emptyLabel.isHidden = true
        }
    }

    // MARK: - 交互

    @objc private func copyCode() {
        guard let code = account?.inviteCode, !code.isEmpty else {
            showToast("邀请码暂不可用")
            return
        }
        UIPasteboard.general.string = code
        showToast("邀请码已复制")
    }

    @objc private func shareTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let controller = InviteShareViewController(account: account)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    /// 填写邀请码绑定邀请人。后端 `user/userInvite/saveData(inviteCode)`,
    /// 一个账号只能绑定一次。
    @objc private func bindInviterTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let alert = UIAlertController(title: "绑定邀请人",
                                      message: "填写邀请人的邀请码，只能绑定一次",
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "邀请码"
            field.autocapitalizationType = .allCharacters
            field.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "绑定", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let code = (alert?.textFields?.first?.text ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let problem = InviteCodeValidator.validate(code) {
                self.showToast(problem)
                return
            }
            self.showLoading("绑定中")
            Task {
                do {
                    try await InviteService.saveInviteCode(code)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("绑定成功")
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

    @objc private func earningsTapped() {
        let controller = InvitationEarningsViewController()
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func ruleTapped() {
        Task {
            do {
                guard let url = try await InviteService.fetchRuleURL() else {
                    await MainActor.run { self.showToast("暂无邀请规则") }
                    return
                }
                await MainActor.run {
                    let controller = WithdrawRuleViewController(url: url)
                    controller.hidesBottomBarWhenPushed = true
                    self.navigationController?.pushViewController(controller, animated: true)
                }
            } catch {
                await MainActor.run { self.showError(error) }
            }
        }
    }
}

// MARK: - 列表

extension InviteCenterViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: InviteRecordCell.reuseID,
                                                for: indexPath)
        if let cell = cell as? InviteRecordCell, rows.indices.contains(indexPath.row) {
            cell.configure(with: rows[indexPath.row], showsMoney: selectedTab == .users)
        }
        return cell
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        guard hasMore, !isLoading, indexPath.row >= rows.count - 3 else { return }
        loadList(reset: false)
    }
}

private final class InviteRecordCell: UITableViewCell {

    static let reuseID = "InviteRecordCell"

    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let detailLabel = UILabel()
    private let timeLabel = UILabel()
    private let amountLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = .clear
        selectionStyle = .none

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 20
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(avatarView)

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        detailLabel.font = Theme.Font.caption
        detailLabel.textColor = Theme.Color.textTertiary
        detailLabel.lineBreakMode = .byTruncatingTail
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(detailLabel)

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(timeLabel)

        amountLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
        amountLabel.textColor = Theme.Color.androidAccent
        amountLabel.textAlignment = .right
        amountLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(amountLabel)

        NSLayoutConstraint.activate([
            avatarView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            avatarView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 40),
            avatarView.heightAnchor.constraint(equalToConstant: 40),

            nameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: amountLabel.leadingAnchor, constant: -8),

            detailLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 3),
            detailLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            detailLabel.trailingAnchor.constraint(lessThanOrEqualTo: amountLabel.leadingAnchor, constant: -8),

            timeLabel.topAnchor.constraint(equalTo: detailLabel.bottomAnchor, constant: 2),
            timeLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),

            amountLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            amountLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }

    func configure(with row: InviteRecordRow, showsMoney: Bool) {
        avatarView.setImage(url: row.userAvatar.flatMap(URL.init(string:)))
        nameLabel.text = row.userName

        var parts: [String] = []
        if let mobile = row.userMobile, !mobile.isEmpty { parts.append(mobile) }
        if let showId = row.userShowId, !showId.isEmpty { parts.append("ID: \(showId)") }
        detailLabel.text = parts.joined(separator: " · ")
        timeLabel.text = row.createTime

        if showsMoney {
            amountLabel.text = "¥\(InviteFormatter.money(row.amount))"
        } else {
            amountLabel.text = "+\(InviteFormatter.diamonds(row.amount))"
        }
    }
}
