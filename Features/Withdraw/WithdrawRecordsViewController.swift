import UIKit

/// 提现记录列表。对应安卓 `WithdrawRecordsActivity` / `WithdrawRecordsFragment`。
final class WithdrawRecordsViewController: BaseViewController {

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var records: [WithdrawRecord] = []
    private var page = 1
    private let pageSize = 20
    private var total = 0
    private var isLoading = false
    private var hasLoadedOnce = false

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "提现记录"
        setupUI()
        load(reset: true)
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 108
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(WithdrawRecordCell.self,
                           forCellReuseIdentifier: WithdrawRecordCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.text = "暂无提现记录"
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    @objc private func pullToRefresh() {
        load(reset: true)
    }

    private func load(reset: Bool) {
        guard !isLoading else {
            refreshControl.endRefreshing()
            return
        }
        isLoading = true
        let targetPage = reset ? 1 : page + 1

        Task {
            do {
                let result = try await WithdrawService.loadRecords(page: targetPage,
                                                                   pageSize: pageSize)
                await MainActor.run {
                    self.isLoading = false
                    self.hasLoadedOnce = true
                    self.refreshControl.endRefreshing()
                    if reset {
                        self.records = result.items
                        self.page = 1
                    } else {
                        self.records.append(contentsOf: result.items)
                        self.page = targetPage
                    }
                    self.total = result.total
                    self.tableView.reloadData()
                    self.updateEmptyState()
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.hasLoadedOnce = true
                    self.refreshControl.endRefreshing()
                    if self.records.isEmpty {
                        self.emptyLabel.text = "加载失败，下拉重试"
                        self.emptyLabel.isHidden = false
                    }
                    self.showError(error)
                }
            }
        }
    }

    private func updateEmptyState() {
        if records.isEmpty {
            emptyLabel.text = "暂无提现记录"
            emptyLabel.isHidden = false
        } else {
            emptyLabel.isHidden = true
        }
    }
}

extension WithdrawRecordsViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        records.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: WithdrawRecordCell.reuseID,
                                                for: indexPath)
        if let cell = cell as? WithdrawRecordCell, records.indices.contains(indexPath.row) {
            cell.configure(with: records[indexPath.row])
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard records.indices.contains(indexPath.row) else { return }
        let detail = WithdrawRecordDetailViewController(record: records[indexPath.row])
        navigationController?.pushViewController(detail, animated: true)
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        guard hasLoadedOnce,
              !isLoading,
              records.count < total,
              indexPath.row >= records.count - 3 else {
            return
        }
        load(reset: false)
    }
}

private final class WithdrawRecordCell: UITableViewCell {

    static let reuseID = "WithdrawRecordCell"

    private let card = UIView()
    private let methodLabel = UILabel()
    private let statusLabel = UILabel()
    private let amountLabel = UILabel()
    private let timeLabel = UILabel()
    private let detailLabel = UILabel()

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

        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerMedium
        card.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(card)

        methodLabel.font = Theme.Font.bodyMedium
        methodLabel.textColor = Theme.Color.textPrimary
        methodLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(methodLabel)

        statusLabel.font = Theme.Font.caption
        statusLabel.textAlignment = .right
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(statusLabel)

        amountLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 22, weight: .semibold)
        amountLabel.textColor = Theme.Color.androidAccent
        amountLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(amountLabel)

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(timeLabel)

        detailLabel.font = Theme.Font.caption
        detailLabel.textColor = Theme.Color.textTertiary
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(detailLabel)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),

            methodLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            methodLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            methodLabel.trailingAnchor.constraint(lessThanOrEqualTo: statusLabel.leadingAnchor, constant: -8),

            statusLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            statusLabel.centerYAnchor.constraint(equalTo: methodLabel.centerYAnchor),

            amountLabel.topAnchor.constraint(equalTo: methodLabel.bottomAnchor, constant: 4),
            amountLabel.leadingAnchor.constraint(equalTo: methodLabel.leadingAnchor),
            amountLabel.trailingAnchor.constraint(lessThanOrEqualTo: timeLabel.leadingAnchor, constant: -8),

            timeLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            timeLabel.centerYAnchor.constraint(equalTo: amountLabel.centerYAnchor),

            detailLabel.topAnchor.constraint(equalTo: amountLabel.bottomAnchor, constant: 2),
            detailLabel.leadingAnchor.constraint(equalTo: methodLabel.leadingAnchor),
            detailLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14)
        ])
    }

    func configure(with record: WithdrawRecord) {
        methodLabel.text = "\(record.methodTitle)提现"
        amountLabel.text = "¥\(WithdrawFormatter.money(record.money))"
        timeLabel.text = record.createTime
        statusLabel.text = record.statusText

        switch record.status {
        case 2:
            statusLabel.textColor = Theme.Color.success
        case 1:
            statusLabel.textColor = Theme.Color.brand
        default:
            statusLabel.textColor = Theme.Color.gold
        }

        detailLabel.text = "消耗 \(WithdrawFormatter.diamonds(record.integralNum)) 星钻 · 到账 ¥\(WithdrawFormatter.money(record.realMoney))"
    }
}
