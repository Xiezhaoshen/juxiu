import UIKit

/// 开播记录。对应安卓 `MineRoomRecordsActivity`:
/// `direct/directSeeding/broadcastRecord` 按天返回,每天多条直播记录。
final class BroadcastRecordsViewController: BaseViewController {

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var range: BroadcastRecordRange = .month
    private var days: [BroadcastRecordDay] = []
    private var rows: [BroadcastRow] = []
    private var page = 1
    private let pageSize = 10
    private var hasMore = false
    private var isLoading = false
    private var requestId = 0

    private enum BroadcastRow {
        case day(String)
        case record(BroadcastRecordRow)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "开播记录"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: range.title, style: .plain, target: self, action: #selector(filterTapped)
        )
        setupUI()
        load(reset: true)
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(BroadcastDayCell.self,
                           forCellReuseIdentifier: BroadcastDayCell.reuseID)
        tableView.register(BroadcastRecordCell.self,
                           forCellReuseIdentifier: BroadcastRecordCell.reuseID)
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
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    @objc private func filterTapped() {
        let sheet = UIAlertController(title: "筛选时间", message: nil, preferredStyle: .actionSheet)
        for option in BroadcastRecordRange.allCases {
            let title = option == range ? "\(option.title)（当前）" : option.title
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                self?.range = option
                self?.navigationItem.rightBarButtonItem?.title = option.title
                self?.load(reset: true)
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let popover = sheet.popoverPresentationController {
            popover.barButtonItem = navigationItem.rightBarButtonItem
        }
        present(sheet, animated: true)
    }

    @objc private func pullToRefresh() {
        load(reset: true)
    }

    private func load(reset: Bool) {
        guard AuthManager.shared.isLoggedIn else {
            refreshControl.endRefreshing()
            return
        }
        if !reset, (isLoading || !hasMore) { return }
        if reset {
            requestId += 1
            page = 1
            hasMore = false
        }
        let currentId = requestId
        let targetPage = reset ? 1 : page + 1
        let bounds = range.bounds()
        isLoading = true
        updateEmptyState()

        Task {
            do {
                let result = try await MyRoomsService.fetchBroadcastRecords(
                    startTime: bounds.start,
                    endTime: bounds.end,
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
                    self.hasMore = result.items.count >= self.pageSize
                        && (result.total == 0 || self.days.count < result.total)
                    self.rebuildRows()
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

    private func rebuildRows() {
        rows = []
        for day in days {
            rows.append(.day(day.dayDate))
            rows.append(contentsOf: day.records.map(BroadcastRow.record))
        }
    }

    private func updateEmptyState() {
        if rows.isEmpty {
            emptyLabel.text = isLoading ? "加载中…" : "暂无开播记录"
            emptyLabel.isHidden = false
        } else {
            emptyLabel.isHidden = true
        }
    }
}

extension BroadcastRecordsViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard rows.indices.contains(indexPath.row) else { return UITableViewCell() }
        switch rows[indexPath.row] {
        case .day(let date):
            let cell = tableView.dequeueReusableCell(withIdentifier: BroadcastDayCell.reuseID,
                                                    for: indexPath)
            (cell as? BroadcastDayCell)?.configure(date: date)
            return cell
        case .record(let record):
            let cell = tableView.dequeueReusableCell(withIdentifier: BroadcastRecordCell.reuseID,
                                                    for: indexPath)
            (cell as? BroadcastRecordCell)?.configure(with: record)
            return cell
        }
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        guard hasMore, !isLoading, indexPath.row >= rows.count - 3 else { return }
        load(reset: false)
    }
}

private final class BroadcastDayCell: UITableViewCell {

    static let reuseID = "BroadcastDayCell"

    private let titleLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        titleLabel.font = Theme.Font.title
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            titleLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(date: String) {
        titleLabel.text = date
    }
}

private final class BroadcastRecordCell: UITableViewCell {

    static let reuseID = "BroadcastRecordCell"

    private let timeLabel = UILabel()
    private let durationLabel = UILabel()
    private let audienceLabel = UILabel()
    private let fansLabel = UILabel()
    private let revenueLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        let card = UIView()
        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerMedium
        card.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(card)

        timeLabel.font = Theme.Font.bodyMedium
        timeLabel.textColor = Theme.Color.textPrimary

        [durationLabel, audienceLabel, fansLabel, revenueLabel].forEach {
            $0.font = Theme.Font.footnote
            $0.textColor = Theme.Color.textSecondary
        }
        revenueLabel.textColor = Theme.Color.androidAccent

        let stack = UIStackView(arrangedSubviews: [timeLabel, durationLabel, audienceLabel,
                                                   fansLabel, revenueLabel])
        stack.axis = .vertical
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),

            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with record: BroadcastRecordRow) {
        timeLabel.text = record.timeRange.isEmpty ? "直播记录" : record.timeRange
        durationLabel.text = "直播时长   \(record.durationText)"
        audienceLabel.text = "在线人数   \(record.onlineNumber)人"
        fansLabel.text = "新粉     \(record.newFans)人"
        revenueLabel.text = "直播收益   \(String(format: "%.2f", record.gold))星钻"
    }
}
