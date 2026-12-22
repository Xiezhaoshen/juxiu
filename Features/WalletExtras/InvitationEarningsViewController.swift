import UIKit

/// 邀请收益。
///
/// 对应安卓 `InvitationEarningsAllActivity`(收益汇总)与
/// `InvitationEarningsBymeActivity`(邀请收益列表,type=1)。
///
/// 只使用后端真实存在的接口:
/// - 汇总:`user/userInvite/myInviteDetail`(`InviteService.fetchAccount`)
/// - 明细:`user/userInvite/inviteIncomeList`(`InviteService.fetchIncome`,type 1 今日 / 2 累计)
///
/// 安卓 `userAccount/getMyInviteUser`(按收益排行/注册时间列被邀请人)后端不存在,
/// 因此本页不做「收益排行」「谁邀请了我」——那部分需要后端补接口。
final class InvitationEarningsViewController: BaseViewController {

    private let summaryCard = UIView()
    private let totalIncomeLabel = UILabel()
    private let todayIncomeLabel = UILabel()
    private let totalInviteLabel = UILabel()
    private let todayInviteLabel = UILabel()
    private let timeControl = UISegmentedControl(items: [InviteTimeType.total.title, InviteTimeType.today.title])
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let emptyLabel = UILabel()
    private let refreshControl = UIRefreshControl()

    private var account: InviteAccount?
    private var timeType: InviteTimeType = .total
    private var rows: [InviteRecordRow] = []
    private var page = 1
    private let pageSize = 10
    private var hasMore = false
    private var isLoading = false
    private var requestId = 0
    private var didLoadOnce = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "邀请收益"
        setupUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard AuthManager.shared.isLoggedIn else { return }
        loadSummary(announceError: !didLoadOnce)
        if !didLoadOnce {
            didLoadOnce = true
            loadList(reset: true)
        }
    }

    // MARK: - UI

    private func setupUI() {
        summaryCard.backgroundColor = Theme.Color.surface
        summaryCard.layer.cornerRadius = Theme.Metric.cornerLarge
        summaryCard.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(summaryCard)

        let stats = UIStackView(arrangedSubviews: [
            makeStat(title: "累计收益", valueLabel: totalIncomeLabel),
            makeStat(title: "今日收益", valueLabel: todayIncomeLabel),
            makeStat(title: "累计邀请", valueLabel: totalInviteLabel),
            makeStat(title: "今日邀请", valueLabel: todayInviteLabel)
        ])
        stats.axis = .horizontal
        stats.distribution = .fillEqually
        stats.translatesAutoresizingMaskIntoConstraints = false
        summaryCard.addSubview(stats)

        timeControl.selectedSegmentIndex = 0
        timeControl.selectedSegmentTintColor = Theme.Color.surfaceElevated
        timeControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textPrimary], for: .selected)
        timeControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        timeControl.addTarget(self, action: #selector(timeChanged), for: .valueChanged)
        timeControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(timeControl)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 80
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(InviteEarningsCell.self, forCellReuseIdentifier: InviteEarningsCell.reuseID)
        tableView.refreshControl = refreshControl
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)

        emptyLabel.text = "暂无邀请收益"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            summaryCard.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            summaryCard.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            summaryCard.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            summaryCard.heightAnchor.constraint(equalToConstant: 96),

            stats.topAnchor.constraint(equalTo: summaryCard.topAnchor),
            stats.leadingAnchor.constraint(equalTo: summaryCard.leadingAnchor),
            stats.trailingAnchor.constraint(equalTo: summaryCard.trailingAnchor),
            stats.bottomAnchor.constraint(equalTo: summaryCard.bottomAnchor),

            timeControl.topAnchor.constraint(equalTo: summaryCard.bottomAnchor, constant: 16),
            timeControl.leadingAnchor.constraint(equalTo: summaryCard.leadingAnchor),
            timeControl.trailingAnchor.constraint(equalTo: summaryCard.trailingAnchor),
            timeControl.heightAnchor.constraint(equalToConstant: 32),

            tableView.topAnchor.constraint(equalTo: timeControl.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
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
        container.addSubview(titleLabel)

        valueLabel.text = "—"
        valueLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        valueLabel.textColor = Theme.Color.textPrimary
        valueLabel.textAlignment = .center
        valueLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(valueLabel)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: container.topAnchor, constant: 28),
            titleLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            valueLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            valueLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor)
        ])
        return container
    }

    // MARK: - 数据

    private func loadSummary(announceError: Bool) {
        Task {
            do {
                let account = try await InviteService.fetchAccount()
                await MainActor.run {
                    self.account = account
                    self.renderSummary()
                }
            } catch {
                await MainActor.run {
                    self.account = nil
                    self.renderSummary()
                    if announceError { self.showError(error) }
                }
            }
        }
    }

    private func renderSummary() {
        guard let account else {
            totalIncomeLabel.text = "—"
            todayIncomeLabel.text = "—"
            totalInviteLabel.text = "—"
            todayInviteLabel.text = "—"
            return
        }
        totalIncomeLabel.text = InviteFormatter.money(account.inviteMoney)
        todayIncomeLabel.text = InviteFormatter.money(account.dayInviteMoney)
        totalInviteLabel.text = InviteFormatter.count(account.inviteNum)
        todayInviteLabel.text = InviteFormatter.count(account.dayInviteNum)
    }

    private func loadList(reset: Bool) {
        guard AuthManager.shared.isLoggedIn else { return }
        if !reset, (isLoading || !hasMore) { return }

        if reset {
            requestId += 1
            page = 1
            rows = []
            hasMore = false
            tableView.reloadData()
        }

        let currentId = requestId
        let targetPage = reset ? 1 : page + 1
        let currentType = timeType
        isLoading = true
        updateEmptyState()

        Task {
            do {
                let result = try await InviteService.fetchIncome(
                    type: currentType,
                    page: targetPage,
                    pageSize: pageSize
                )
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    if reset {
                        self.rows = result.items.map(\.recordRow)
                        self.page = 1
                    } else {
                        self.rows.append(contentsOf: result.items.map(\.recordRow))
                        self.page = targetPage
                    }
                    self.hasMore = result.items.count >= self.pageSize
                        && (result.total == 0 || self.rows.count < result.total)
                    self.tableView.reloadData()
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
            emptyLabel.text = isLoading ? "加载中…" : "暂无邀请收益"
            emptyLabel.isHidden = false
        } else {
            emptyLabel.isHidden = true
        }
    }

    // MARK: - 交互

    @objc private func timeChanged() {
        let types: [InviteTimeType] = [.total, .today]
        guard types.indices.contains(timeControl.selectedSegmentIndex) else { return }
        timeType = types[timeControl.selectedSegmentIndex]
        loadList(reset: true)
    }

    @objc private func pullToRefresh() {
        loadSummary(announceError: false)
        loadList(reset: true)
    }
}

// MARK: - 列表

extension InvitationEarningsViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: InviteEarningsCell.reuseID, for: indexPath)
        if let cell = cell as? InviteEarningsCell, rows.indices.contains(indexPath.row) {
            cell.configure(with: rows[indexPath.row])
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

// MARK: - 单元格

private final class InviteEarningsCell: UITableViewCell {

    static let reuseID = "InviteEarningsCell"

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

    func configure(with row: InviteRecordRow) {
        avatarView.setImage(url: row.userAvatar.flatMap(URL.init(string:)))
        nameLabel.text = row.userName

        var parts: [String] = []
        if let mobile = row.userMobile, !mobile.isEmpty { parts.append(mobile) }
        if let showId = row.userShowId, !showId.isEmpty { parts.append("ID: \(showId)") }
        detailLabel.text = parts.joined(separator: " · ")
        timeLabel.text = row.createTime
        amountLabel.text = "+\(InviteFormatter.diamonds(row.amount))"
    }
}
