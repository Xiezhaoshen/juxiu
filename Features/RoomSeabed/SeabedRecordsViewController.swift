import UIKit

enum SeabedRecordKind: Int {
    case consume = 0
    case explore = 1
}

/// 海底探险记录页：消费记录 / 探险列表两段。
///
/// 消费记录来自 `consumeRecord`（后端返回 `TableDataInfo`，当前不分页）；
/// 探险记录来自 `exploreRecord`（后端会 `startPage()`，页面一次取 100 条）。
final class SeabedRecordsViewController: BaseViewController {

    private var kind: SeabedRecordKind
    private let segmented = UISegmentedControl(items: ["消费记录", "探险列表"])
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var consumeRecords: [SeabedConsumeRecord] = []
    private var exploreRecords: [SeabedExploreRecord] = []
    private var requestId = 0

    init(kind: SeabedRecordKind) {
        self.kind = kind
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "游戏记录"
        setupUI()
        segmented.selectedSegmentIndex = kind.rawValue
        updateEmptyState()
        load(showSpinner: true)
    }

    private func setupUI() {
        segmented.selectedSegmentTintColor = Theme.Color.surfaceElevated
        segmented.backgroundColor = Theme.Color.surface
        segmented.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        segmented.setTitleTextAttributes([.foregroundColor: Theme.Color.textPrimary], for: .selected)
        segmented.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        segmented.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmented)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 110
        tableView.dataSource = self
        tableView.delegate = self
        tableView.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: 24, right: 0)
        tableView.register(SeabedConsumeRecordCell.self,
                           forCellReuseIdentifier: SeabedConsumeRecordCell.reuseID)
        tableView.register(SeabedExploreRecordCell.self,
                           forCellReuseIdentifier: SeabedExploreRecordCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.font = Theme.Font.body
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            segmented.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            segmented.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            segmented.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            tableView.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerYAnchor.constraint(equalTo: tableView.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])
    }

    @objc private func segmentChanged() {
        kind = SeabedRecordKind(rawValue: segmented.selectedSegmentIndex) ?? .consume
        tableView.reloadData()
        updateEmptyState()
    }

    @objc private func pullToRefresh() {
        load(showSpinner: false)
    }

    private func load(showSpinner: Bool) {
        guard AuthManager.shared.isLoggedIn else {
            emptyLabel.isHidden = false
            emptyLabel.text = "请先登录后查看记录"
            refreshControl.endRefreshing()
            return
        }

        requestId += 1
        let current = requestId
        if showSpinner {
            showLoading("加载记录")
        }

        Task {
            do {
                async let consumeTask = RoomSeabedService.fetchConsumeRecords()
                async let exploreTask = RoomSeabedService.fetchExploreRecords()
                let result = try await (consumeTask, exploreTask)

                await MainActor.run {
                    self.refreshControl.endRefreshing()
                    guard current == self.requestId else { return }
                    self.hideLoading()
                    self.consumeRecords = result.0
                    self.exploreRecords = result.1
                    self.tableView.reloadData()
                    self.updateEmptyState()
                }
            } catch {
                await MainActor.run {
                    self.refreshControl.endRefreshing()
                    guard current == self.requestId else { return }
                    self.hideLoading()
                    self.showError(error)
                    let currentCount = self.kind == .consume
                        ? self.consumeRecords.count
                        : self.exploreRecords.count
                    if currentCount == 0 {
                        self.emptyLabel.isHidden = false
                        self.emptyLabel.text = "加载失败，下拉重试"
                    }
                }
            }
        }
    }

    private var currentCount: Int {
        switch kind {
        case .consume:
            return consumeRecords.count
        case .explore:
            return exploreRecords.count
        }
    }

    private func updateEmptyState() {
        emptyLabel.isHidden = currentCount > 0
        guard currentCount == 0 else { return }
        switch kind {
        case .consume:
            emptyLabel.text = "暂无消费记录"
        case .explore:
            emptyLabel.text = "暂无探险记录"
        }
    }
}

extension SeabedRecordsViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        currentCount
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch kind {
        case .consume:
            guard let cell = tableView.dequeueReusableCell(
                withIdentifier: SeabedConsumeRecordCell.reuseID,
                for: indexPath
            ) as? SeabedConsumeRecordCell else {
                return UITableViewCell()
            }
            if consumeRecords.indices.contains(indexPath.row) {
                cell.configure(record: consumeRecords[indexPath.row])
            }
            return cell

        case .explore:
            guard let cell = tableView.dequeueReusableCell(
                withIdentifier: SeabedExploreRecordCell.reuseID,
                for: indexPath
            ) as? SeabedExploreRecordCell else {
                return UITableViewCell()
            }
            if exploreRecords.indices.contains(indexPath.row) {
                cell.configure(record: exploreRecords[indexPath.row])
            }
            return cell
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
    }
}
