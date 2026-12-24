import UIKit

/// 排行榜。
///
/// 对应 Android 的 `HomeRankActivity` / `RoomRankActivity` 那一组。
/// 结构:顶部三个领奖台 + 下面完整列表。
///
/// 数据层直接复用了房间榜的 `RankTable` —— 它已经处理了「服务端不返回名次时
/// 按顺序补齐」这件麻烦事(见 `RankTable.init`)。
final class RankingViewController: BaseViewController {

    private let scopeControl = UISegmentedControl(items: RankScope.allCases.map(\.title))
    private let periodControl = UISegmentedControl(items: RankPeriod.allCases.map(\.title))
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var scope: RankScope = .wealth
    private var period: RankPeriod = .daily
    private var table: RankTable = RankTable(rawEntries: [])
    private var isLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "排行榜"
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(title: "更多榜单", style: .plain, target: self, action: #selector(extrasTapped)),
            UIBarButtonItem(title: "规则", style: .plain, target: self, action: #selector(rulesTapped))
        ]
        setupUI()
        Task { await load() }
    }

    @objc private func extrasTapped() {
        navigationController?.pushViewController(RankingExtrasViewController(), animated: true)
    }

    @objc private func rulesTapped() {
        navigationController?.pushViewController(RankingRulesViewController(), animated: true)
    }

    private func setupUI() {
        scopeControl.selectedSegmentIndex = 0
        scopeControl.selectedSegmentTintColor = Theme.Color.brand
        scopeControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        scopeControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        scopeControl.addTarget(self, action: #selector(scopeChanged), for: .valueChanged)
        scopeControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scopeControl)

        periodControl.selectedSegmentIndex = 0
        periodControl.selectedSegmentTintColor = Theme.Color.surfaceElevated
        periodControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textPrimary], for: .selected)
        periodControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textTertiary], for: .normal)
        periodControl.addTarget(self, action: #selector(periodChanged), for: .valueChanged)
        periodControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(periodControl)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.register(RankingCell.self, forCellReuseIdentifier: RankingCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "榜单还空着"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            scopeControl.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            scopeControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            scopeControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            scopeControl.heightAnchor.constraint(equalToConstant: 32),

            periodControl.topAnchor.constraint(equalTo: scopeControl.bottomAnchor, constant: 8),
            periodControl.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            periodControl.widthAnchor.constraint(equalToConstant: 260),
            periodControl.heightAnchor.constraint(equalToConstant: 28),

            tableView.topAnchor.constraint(equalTo: periodControl.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        Task { await load() }
    }

    @objc private func scopeChanged() {
        guard let scope = RankScope(rawValue: scopeControl.selectedSegmentIndex + 1) else { return }
        self.scope = scope
        Task { await load() }
    }

    @objc private func periodChanged() {
        guard let period = RankPeriod(rawValue: periodControl.selectedSegmentIndex + 1) else { return }
        self.period = period
        Task { await load() }
    }

    private func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        let requestedScope = scope
        let requestedPeriod = period

        do {
            let table = try await RankingService.fetchUsers(scope: requestedScope,
                                                            period: requestedPeriod)
            await MainActor.run {
                // 用户在请求返回前切了 Tab,别把数据画到错的榜上
                guard requestedScope == scope, requestedPeriod == period else { return }
                self.table = table
                refreshControl.endRefreshing()
                tableView.reloadData()
                emptyLabel.isHidden = !table.isEmpty
            }
        } catch {
            await MainActor.run {
                guard requestedScope == scope, requestedPeriod == period else { return }
                refreshControl.endRefreshing()
                emptyLabel.isHidden = !table.isEmpty
                showError(error)
            }
        }
    }
}

// MARK: - 列表

extension RankingViewController: UITableViewDataSource {

    func numberOfSections(in tableView: UITableView) -> Int {
        1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        table.entries.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: RankingCell.reuseID, for: indexPath)
        guard let cell = cell as? RankingCell, table.entries.indices.contains(indexPath.row) else {
            return cell
        }
        cell.configure(with: table.entries[indexPath.row])
        return cell
    }
}

// MARK: - 单元格

private final class RankingCell: UITableViewCell {

    static let reuseID = "RankingCell"

    private let rankLabel = UILabel()
    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let scoreLabel = UILabel()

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
        contentView.layer.cornerRadius = Theme.Metric.cornerMedium

        rankLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .bold)
        rankLabel.textAlignment = .center
        rankLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(rankLabel)

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 20
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(avatarView)

        nameLabel.font = Theme.Font.body
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        scoreLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        scoreLabel.textColor = Theme.Color.gold
        scoreLabel.textAlignment = .right
        scoreLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(scoreLabel)

        NSLayoutConstraint.activate([
            rankLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            rankLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            rankLabel.widthAnchor.constraint(equalToConstant: 32),

            avatarView.leadingAnchor.constraint(equalTo: rankLabel.trailingAnchor, constant: 6),
            avatarView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 40),
            avatarView.heightAnchor.constraint(equalToConstant: 40),

            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),
            nameLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: scoreLabel.leadingAnchor, constant: -8),

            scoreLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            scoreLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }

    func configure(with entry: RankEntry) {
        let rank = entry.rank ?? 0
        rankLabel.text = "\(rank)"

        // 前三名用品牌色/金银铜区分,其余用灰色
        switch rank {
        case 1:
            rankLabel.textColor = Theme.Color.gold
        case 2, 3:
            rankLabel.textColor = Theme.Color.brand
        default:
            rankLabel.textColor = Theme.Color.textTertiary
        }

        nameLabel.text = entry.nickname
        scoreLabel.text = entry.scoreText
        avatarView.setImage(url: entry.avatar.flatMap(URL.init(string:)))
        contentView.backgroundColor = rank <= 3
            ? Theme.Color.brand.withAlphaComponent(0.08)
            : Theme.Color.surface
    }
}
