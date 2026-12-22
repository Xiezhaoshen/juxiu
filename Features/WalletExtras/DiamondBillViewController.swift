import UIKit

/// 钻石明细。
///
/// 对应安卓:
/// - `UserWalletDiamondFragment`(钱包页的「钻石」分类)
/// - `WithdrawDetailsFragment(type = 1)` 的「收益明细」
///
/// 使用后端真实接口 `bill/integralBill/diamondList`:
/// 支持 `inOut`(收入/支出)、`monthDay`(yyyy-MM)与分页。
final class DiamondBillViewController: BaseViewController {

    private let balanceLabel = UILabel()
    private let filterControl = UISegmentedControl(items: DiamondBillFilter.allCases.map(\.title))
    private let monthLabel = UILabel()
    private let previousMonthButton = UIButton(type: .system)
    private let nextMonthButton = UIButton(type: .system)
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let emptyLabel = UILabel()
    private let refreshControl = UIRefreshControl()

    private var records: [DiamondBillRecord] = []
    private var filter: DiamondBillFilter = .all
    private var month = BillMonthNavigator.currentMonth()
    private var page = 1
    private let pageSize = 10
    private var hasMore = false
    private var isLoading = false
    private var requestId = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "钻石明细"
        setupUI()
        updateMonthControls()
        load(reset: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadBalance()
    }

    // MARK: - UI

    private func setupUI() {
        let balanceCard = UIView()
        balanceCard.backgroundColor = Theme.Color.surface
        balanceCard.layer.cornerRadius = Theme.Metric.cornerLarge
        balanceCard.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(balanceCard)

        let balanceTitle = UILabel()
        balanceTitle.text = "钻石余额"
        balanceTitle.font = Theme.Font.footnote
        balanceTitle.textColor = Theme.Color.textSecondary
        balanceTitle.translatesAutoresizingMaskIntoConstraints = false
        balanceCard.addSubview(balanceTitle)

        balanceLabel.text = "—"
        balanceLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 24, weight: .semibold)
        balanceLabel.textColor = Theme.Color.gold
        balanceLabel.translatesAutoresizingMaskIntoConstraints = false
        balanceCard.addSubview(balanceLabel)

        filterControl.selectedSegmentIndex = 0
        filterControl.selectedSegmentTintColor = Theme.Color.brand
        filterControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        filterControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        filterControl.addTarget(self, action: #selector(filterChanged), for: .valueChanged)
        filterControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(filterControl)

        monthLabel.font = Theme.Font.bodyMedium
        monthLabel.textColor = Theme.Color.textPrimary
        monthLabel.textAlignment = .center
        monthLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(monthLabel)

        configureMonthButton(previousMonthButton, title: "‹")
        previousMonthButton.accessibilityLabel = "上个月"
        previousMonthButton.addTarget(self, action: #selector(previousMonthTapped), for: .touchUpInside)

        configureMonthButton(nextMonthButton, title: "›")
        nextMonthButton.accessibilityLabel = "下个月"
        nextMonthButton.addTarget(self, action: #selector(nextMonthTapped), for: .touchUpInside)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(DiamondBillCell.self, forCellReuseIdentifier: DiamondBillCell.reuseID)
        tableView.refreshControl = refreshControl
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)

        emptyLabel.text = "暂无钻石明细"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            balanceCard.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            balanceCard.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            balanceCard.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            balanceCard.heightAnchor.constraint(equalToConstant: 88),

            balanceTitle.topAnchor.constraint(equalTo: balanceCard.topAnchor, constant: 16),
            balanceTitle.leadingAnchor.constraint(equalTo: balanceCard.leadingAnchor, constant: 16),

            balanceLabel.leadingAnchor.constraint(equalTo: balanceTitle.leadingAnchor),
            balanceLabel.topAnchor.constraint(equalTo: balanceTitle.bottomAnchor, constant: 4),

            filterControl.topAnchor.constraint(equalTo: balanceCard.bottomAnchor, constant: 16),
            filterControl.leadingAnchor.constraint(equalTo: balanceCard.leadingAnchor),
            filterControl.trailingAnchor.constraint(equalTo: balanceCard.trailingAnchor),
            filterControl.heightAnchor.constraint(equalToConstant: 32),

            monthLabel.topAnchor.constraint(equalTo: filterControl.bottomAnchor, constant: 12),
            monthLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            previousMonthButton.centerYAnchor.constraint(equalTo: monthLabel.centerYAnchor),
            previousMonthButton.leadingAnchor.constraint(equalTo: balanceCard.leadingAnchor),
            previousMonthButton.widthAnchor.constraint(equalToConstant: 44),
            previousMonthButton.heightAnchor.constraint(equalToConstant: 36),

            nextMonthButton.centerYAnchor.constraint(equalTo: monthLabel.centerYAnchor),
            nextMonthButton.trailingAnchor.constraint(equalTo: balanceCard.trailingAnchor),
            nextMonthButton.widthAnchor.constraint(equalToConstant: 44),
            nextMonthButton.heightAnchor.constraint(equalToConstant: 36),

            tableView.topAnchor.constraint(equalTo: monthLabel.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    private func configureMonthButton(_ button: UIButton, title: String) {
        button.setTitle(title, for: .normal)
        button.setTitleColor(Theme.Color.textPrimary, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 28, weight: .medium)
        button.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(button)
    }

    private func updateMonthControls() {
        monthLabel.text = BillMonthNavigator.displayTitle(month)
        previousMonthButton.isEnabled = BillMonthNavigator.canGoBackward(from: month)
        nextMonthButton.isEnabled = BillMonthNavigator.canGoForward(from: month)
        previousMonthButton.alpha = previousMonthButton.isEnabled ? 1 : 0.35
        nextMonthButton.alpha = nextMonthButton.isEnabled ? 1 : 0.35
    }

    // MARK: - 数据

    private func loadBalance() {
        guard AuthManager.shared.isLoggedIn else { return }
        Task {
            do {
                let value = try await WalletExtrasService.fetchDiamondBalance()
                await MainActor.run {
                    self.balanceLabel.text = WalletBill.format(value)
                }
            } catch {
                await MainActor.run {
                    self.balanceLabel.text = "—"
                }
                Log.warn("读取钻石余额失败:\((error as? LocalizedError)?.errorDescription ?? "")")
            }
        }
    }

    private func load(reset: Bool) {
        guard AuthManager.shared.isLoggedIn else { return }
        if !reset, (isLoading || !hasMore) { return }

        if reset {
            requestId += 1
            page = 1
            records = []
            hasMore = false
            tableView.reloadData()
        }

        let currentId = requestId
        let targetPage = reset ? 1 : page + 1
        let currentFilter = filter
        let currentMonth = month
        isLoading = true
        updateEmptyState()

        Task {
            do {
                let result = try await WalletExtrasService.fetchDiamondBills(
                    filter: currentFilter,
                    month: currentMonth,
                    page: targetPage,
                    pageSize: pageSize
                )
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    if reset {
                        self.records = result.items
                        self.page = 1
                    } else {
                        self.records.append(contentsOf: result.items)
                        self.page = targetPage
                    }
                    self.hasMore = result.items.count >= self.pageSize
                        && (result.total == 0 || self.records.count < result.total)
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
        if records.isEmpty {
            emptyLabel.text = isLoading ? "加载中…" : "暂无钻石明细"
            emptyLabel.isHidden = false
        } else {
            emptyLabel.isHidden = true
        }
    }

    // MARK: - 交互

    @objc private func filterChanged() {
        guard let selected = DiamondBillFilter(rawValue: filterControl.selectedSegmentIndex) else { return }
        filter = selected
        load(reset: true)
    }

    @objc private func previousMonthTapped() {
        guard BillMonthNavigator.canGoBackward(from: month) else { return }
        month = BillMonthNavigator.shifted(month, by: -1)
        updateMonthControls()
        load(reset: true)
    }

    @objc private func nextMonthTapped() {
        guard BillMonthNavigator.canGoForward(from: month) else { return }
        month = BillMonthNavigator.shifted(month, by: 1)
        updateMonthControls()
        load(reset: true)
    }

    @objc private func pullToRefresh() {
        loadBalance()
        load(reset: true)
    }
}

// MARK: - 列表

extension DiamondBillViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        records.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: DiamondBillCell.reuseID, for: indexPath)
        if let cell = cell as? DiamondBillCell, records.indices.contains(indexPath.row) {
            cell.configure(with: records[indexPath.row])
        }
        return cell
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        guard hasMore, !isLoading, indexPath.row >= records.count - 3 else { return }
        load(reset: false)
    }
}

// MARK: - 单元格

private final class DiamondBillCell: UITableViewCell {

    static let reuseID = "DiamondBillCell"

    private let titleLabel = UILabel()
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
        contentView.backgroundColor = Theme.Color.surface
        contentView.layer.cornerRadius = Theme.Metric.cornerSmall

        titleLabel.font = Theme.Font.body
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(timeLabel)

        amountLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        amountLabel.textAlignment = .right
        amountLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(amountLabel)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: amountLabel.leadingAnchor, constant: -8),

            timeLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            timeLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),

            amountLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            amountLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])

        contentView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16).isActive = true
        contentView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16).isActive = true
        contentView.topAnchor.constraint(equalTo: topAnchor, constant: 3).isActive = true
        contentView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3).isActive = true
    }

    func configure(with record: DiamondBillRecord) {
        titleLabel.text = record.title
        timeLabel.text = String(record.time.prefix(16))
        amountLabel.text = record.amountText
        amountLabel.textColor = record.isIncome ? Theme.Color.success : Theme.Color.textPrimary
    }
}
