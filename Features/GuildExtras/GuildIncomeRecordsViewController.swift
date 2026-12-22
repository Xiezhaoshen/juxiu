import UIKit

/// 公会流水。对应安卓 `FamilyIncomeRecordsActivity` / `FamilyIncomeRecordsFragment`。
final class GuildIncomeRecordsViewController: BaseViewController {

    private let unionId: String
    private let typeControl = UISegmentedControl(items: GuildIncomeType.allCases.map(\.shortTitle))
    private let dateControl = UISegmentedControl(items: GuildIncomeDateType.allCases.map(\.title))
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var type: GuildIncomeType = .roomGift
    private var dateType: GuildIncomeDateType = .month
    private var days: [GuildIncomeDay] = []
    private var rows: [GuildIncomeRow] = []
    private var page = 1
    private let pageSize = 20
    private var hasMore = false
    private var isLoading = false
    private var requestId = 0

    init(unionId: String) {
        self.unionId = unionId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "公会流水"
        setupUI()
        load(reset: true)
    }

    private func setupUI() {
        typeControl.selectedSegmentIndex = 0
        typeControl.selectedSegmentTintColor = Theme.Color.brand
        typeControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        typeControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        typeControl.addTarget(self, action: #selector(typeChanged), for: .valueChanged)
        typeControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(typeControl)

        dateControl.selectedSegmentIndex = 2
        dateControl.selectedSegmentTintColor = Theme.Color.surfaceElevated
        dateControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textPrimary], for: .selected)
        dateControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        dateControl.addTarget(self, action: #selector(dateChanged), for: .valueChanged)
        dateControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(dateControl)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .singleLine
        tableView.separatorColor = Theme.Color.separator
        tableView.separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 0)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(GuildIncomeDayCell.self,
                           forCellReuseIdentifier: GuildIncomeDayCell.reuseID)
        tableView.register(GuildIncomeDetailCell.self,
                           forCellReuseIdentifier: GuildIncomeDetailCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            typeControl.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            typeControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            typeControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            typeControl.heightAnchor.constraint(equalToConstant: 32),

            dateControl.topAnchor.constraint(equalTo: typeControl.bottomAnchor, constant: 8),
            dateControl.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            dateControl.widthAnchor.constraint(equalToConstant: 220),
            dateControl.heightAnchor.constraint(equalToConstant: 28),

            tableView.topAnchor.constraint(equalTo: dateControl.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, multiplier: 0.8)
        ])
    }

    // MARK: - 数据

    @objc private func typeChanged() {
        let all = GuildIncomeType.allCases
        guard all.indices.contains(typeControl.selectedSegmentIndex) else { return }
        type = all[typeControl.selectedSegmentIndex]
        load(reset: true)
    }

    @objc private func dateChanged() {
        let all = GuildIncomeDateType.allCases
        guard all.indices.contains(dateControl.selectedSegmentIndex) else { return }
        dateType = all[dateControl.selectedSegmentIndex]
        load(reset: true)
    }

    @objc private func pullToRefresh() {
        load(reset: true)
    }

    private func load(reset: Bool) {
        if !reset, (isLoading || !hasMore) { return }
        if reset {
            requestId += 1
            page = 1
            days = []
            rows = []
            hasMore = false
            tableView.reloadData()
        }
        let currentId = requestId
        let targetPage = reset ? 1 : page + 1
        isLoading = true
        if reset { updateEmptyState() }

        Task {
            do {
                let result = try await GuildExtrasService.fetchIncomeRecords(
                    unionId: unionId,
                    type: type,
                    dateType: dateType,
                    page: targetPage,
                    pageSize: pageSize
                )
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    if reset {
                        self.days = result.items
                        self.page = 1
                    } else {
                        self.days.append(contentsOf: result.items)
                        self.page = targetPage
                    }
                    self.rows = GuildIncomeRow.flatten(self.days)
                    self.hasMore = result.items.count >= self.pageSize
                        && (result.total == 0 || self.days.count < result.total)
                    self.tableView.reloadData()
                    self.updateEmptyState()
                }
            } catch {
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    if reset {
                        self.days = []
                        self.rows = []
                        self.tableView.reloadData()
                    }
                    self.hasMore = false
                    self.updateEmptyState()
                    self.showError(error)
                }
            }
        }
    }

    private func updateEmptyState() {
        if rows.isEmpty {
            emptyLabel.text = isLoading ? "加载中…" : "暂无公会流水"
            emptyLabel.isHidden = false
        } else {
            emptyLabel.isHidden = true
        }
    }
}

extension GuildIncomeRecordsViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard rows.indices.contains(indexPath.row) else { return UITableViewCell() }
        switch rows[indexPath.row] {
        case .day(let day):
            let cell = tableView.dequeueReusableCell(withIdentifier: GuildIncomeDayCell.reuseID,
                                                    for: indexPath)
            (cell as? GuildIncomeDayCell)?.configure(with: day)
            return cell
        case .detail(let detail):
            let cell = tableView.dequeueReusableCell(withIdentifier: GuildIncomeDetailCell.reuseID,
                                                    for: indexPath)
            (cell as? GuildIncomeDetailCell)?.configure(with: detail)
            return cell
        }
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        guard rows.indices.contains(indexPath.row) else { return 44 }
        switch rows[indexPath.row] {
        case .day: return 56
        case .detail: return 44
        }
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        guard hasMore, !isLoading, indexPath.row >= rows.count - 3 else { return }
        load(reset: false)
    }
}

private final class GuildIncomeDayCell: UITableViewCell {

    static let reuseID = "GuildIncomeDayCell"

    private let dateLabel = UILabel()
    private let amountLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = Theme.Color.surface
        selectionStyle = .none

        dateLabel.font = Theme.Font.bodyMedium
        dateLabel.textColor = Theme.Color.textPrimary
        dateLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(dateLabel)

        amountLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
        amountLabel.textColor = Theme.Color.androidAccent
        amountLabel.textAlignment = .right
        amountLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(amountLabel)

        NSLayoutConstraint.activate([
            dateLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            dateLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            amountLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            amountLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            dateLabel.trailingAnchor.constraint(lessThanOrEqualTo: amountLabel.leadingAnchor, constant: -12)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with day: GuildIncomeDay) {
        dateLabel.text = day.dayDate
        amountLabel.text = String(format: "%.2f", day.incomeNum)
    }
}

private final class GuildIncomeDetailCell: UITableViewCell {

    static let reuseID = "GuildIncomeDetailCell"

    private let messageLabel = UILabel()
    private let amountLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = Theme.Color.surface
        selectionStyle = .none

        messageLabel.font = Theme.Font.footnote
        messageLabel.textColor = Theme.Color.textSecondary
        messageLabel.numberOfLines = 1
        messageLabel.lineBreakMode = .byTruncatingTail
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(messageLabel)

        amountLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 14, weight: .regular)
        amountLabel.textColor = Theme.Color.textPrimary
        amountLabel.textAlignment = .right
        amountLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(amountLabel)

        NSLayoutConstraint.activate([
            messageLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 28),
            messageLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            amountLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            amountLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            messageLabel.trailingAnchor.constraint(lessThanOrEqualTo: amountLabel.leadingAnchor, constant: -12)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with detail: GuildIncomeDetail) {
        messageLabel.text = detail.message.isEmpty ? "礼物收益" : detail.message
        amountLabel.text = String(format: "%.2f", detail.incomeNum)
    }
}
