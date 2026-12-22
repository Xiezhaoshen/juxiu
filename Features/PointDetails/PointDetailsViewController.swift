import UIKit

/// 积分明细。
///
/// 对应 Android `PointsDetailsActivity`(三个 Tab) + `PointsDetailsFragment`(分页列表),
/// 接口是 `bill/pointBill/list`。分页 10 条,与 Android 一致。
final class PointDetailsViewController: BaseViewController {

    private let kindControl = UISegmentedControl(items: PointBillKind.allCases.map { $0.title })
    private let balanceLabel = UILabel()
    private let pointTableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var kind: PointBillKind = .all
    private var items: [PointBillItem] = []
    private let pageSize = 10
    private var page = 1
    private var hasMore = false
    private var isLoading = false
    private var requestId = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "积分明细"
        setupUI()
        load(reset: true)
        loadBalance()
    }

    private func setupUI() {
        balanceLabel.font = Theme.Font.footnote
        balanceLabel.textColor = Theme.Color.textSecondary
        balanceLabel.text = "当前积分：--"
        balanceLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(balanceLabel)

        kindControl.selectedSegmentIndex = 0
        kindControl.selectedSegmentTintColor = Theme.Color.brand
        kindControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        kindControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        kindControl.addTarget(self, action: #selector(kindChanged), for: .valueChanged)
        kindControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(kindControl)

        pointTableView.backgroundColor = .clear
        pointTableView.separatorStyle = .none
        pointTableView.rowHeight = 68
        pointTableView.dataSource = self
        pointTableView.delegate = self
        pointTableView.register(PointBillCell.self, forCellReuseIdentifier: PointBillCell.reuseID)
        pointTableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        pointTableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pointTableView)

        emptyLabel.text = "暂无积分记录"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            balanceLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            balanceLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            balanceLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            kindControl.topAnchor.constraint(equalTo: balanceLabel.bottomAnchor, constant: 10),
            kindControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            kindControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            kindControl.heightAnchor.constraint(equalToConstant: 32),

            pointTableView.topAnchor.constraint(equalTo: kindControl.bottomAnchor, constant: 8),
            pointTableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pointTableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            pointTableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    @objc private func kindChanged() {
        guard PointBillKind.allCases.indices.contains(kindControl.selectedSegmentIndex) else { return }
        kind = PointBillKind.allCases[kindControl.selectedSegmentIndex]
        items = []
        page = 1
        hasMore = false
        emptyLabel.isHidden = true
        pointTableView.reloadData()
        load(reset: true)
    }

    @objc private func pullToRefresh() {
        load(reset: true)
    }

    private func loadBalance() {
        Task {
            do {
                let value = try await PointDetailsService.fetchPointBalance()
                guard let value else { return }
                await MainActor.run {
                    self.balanceLabel.text = "当前积分：\(ProfileSnapshot.formatBalance(value))"
                }
            } catch {
                // 余额只是页头增强项,加载失败时保持「--」,不影响明细列表。
            }
        }
    }

    private func load(reset: Bool) {
        guard AuthManager.shared.isLoggedIn else {
            refreshControl.endRefreshing()
            if items.isEmpty {
                emptyLabel.text = "登录后查看积分明细"
                emptyLabel.isHidden = false
            }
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
        let targetKind = kind
        let targetPageSize = pageSize
        isLoading = true

        Task {
            do {
                let result = try await PointDetailsService.fetch(
                    kind: targetKind,
                    page: targetPage,
                    pageSize: targetPageSize
                )
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    if reset {
                        self.items = result.items
                        self.page = 1
                    } else {
                        self.items.append(contentsOf: result.items)
                        self.page = targetPage
                    }
                    self.hasMore = result.items.count >= self.pageSize
                    self.emptyLabel.text = "暂无积分记录"
                    self.emptyLabel.isHidden = !self.items.isEmpty
                    self.pointTableView.reloadData()
                }
            } catch {
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    if self.items.isEmpty {
                        self.emptyLabel.text = (error as? LocalizedError)?.errorDescription ?? "加载失败"
                        self.emptyLabel.isHidden = false
                    }
                    self.showError(error)
                }
            }
        }
    }
}

// MARK: - 列表

extension PointDetailsViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: PointBillCell.reuseID, for: indexPath)
        guard let cell = cell as? PointBillCell, items.indices.contains(indexPath.row) else {
            return cell
        }
        cell.configure(with: items[indexPath.row])
        return cell
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        guard hasMore, !isLoading, indexPath.row >= items.count - 3 else { return }
        load(reset: false)
    }
}

// MARK: - 单元格

private final class PointBillCell: UITableViewCell {

    static let reuseID = "PointBillCell"

    private let summaryLabel = UILabel()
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

        summaryLabel.font = Theme.Font.body
        summaryLabel.textColor = Theme.Color.textPrimary
        summaryLabel.lineBreakMode = .byTruncatingTail
        summaryLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(summaryLabel)

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(timeLabel)

        amountLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        amountLabel.textAlignment = .right
        amountLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(amountLabel)

        NSLayoutConstraint.activate([
            summaryLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            summaryLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            summaryLabel.trailingAnchor.constraint(lessThanOrEqualTo: amountLabel.leadingAnchor, constant: -8),

            timeLabel.leadingAnchor.constraint(equalTo: summaryLabel.leadingAnchor),
            timeLabel.topAnchor.constraint(equalTo: summaryLabel.bottomAnchor, constant: 4),

            amountLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            amountLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])

        contentView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16).isActive = true
        contentView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16).isActive = true
        contentView.topAnchor.constraint(equalTo: topAnchor, constant: 3).isActive = true
        contentView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3).isActive = true
    }

    func configure(with item: PointBillItem) {
        summaryLabel.text = item.summary
        timeLabel.text = item.displayTime
        amountLabel.text = item.amountText
        amountLabel.textColor = item.isIncome ? Theme.Color.success : Theme.Color.textPrimary
    }
}
