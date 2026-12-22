import UIKit

/// 公会榜 / 小时榜。对应安卓 `HomeRankActivity` 的「公会榜」tab
/// 与 `RoomHourRankPop`。
final class RankingExtrasViewController: BaseViewController {

    private let modeControl = UISegmentedControl(items: ["公会榜", "小时榜"])
    private let periodControl = UISegmentedControl(items: RankPeriod.allCases.map(\.title))
    private let hourlyControls = UIStackView()
    private let hourTypeControl = UISegmentedControl(items: HourRankType.allCases.map(\.title))
    private let hourPeriodControl = UISegmentedControl(items: ["本期", "上期"])
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var mode = 0
    private var period: RankPeriod = .daily
    private var hourType: HourRankType = .live
    private var hourCurrent = true
    private var guilds: [GuildRankEntry] = []
    private var hours: [HourRankEntry] = []
    private var isLoading = false
    private var requestId = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "更多榜单"
        setupUI()
        load()
    }

    private func setupUI() {
        modeControl.selectedSegmentIndex = 0
        modeControl.selectedSegmentTintColor = Theme.Color.brand
        modeControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        modeControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        modeControl.addTarget(self, action: #selector(modeChanged), for: .valueChanged)
        modeControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(modeControl)

        periodControl.selectedSegmentIndex = 0
        periodControl.selectedSegmentTintColor = Theme.Color.surfaceElevated
        periodControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textPrimary], for: .selected)
        periodControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textTertiary], for: .normal)
        periodControl.addTarget(self, action: #selector(periodChanged), for: .valueChanged)
        periodControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(periodControl)

        hourlyControls.axis = .horizontal
        hourlyControls.spacing = 8
        hourlyControls.distribution = .fillEqually
        hourlyControls.translatesAutoresizingMaskIntoConstraints = false
        hourTypeControl.selectedSegmentIndex = 0
        hourTypeControl.selectedSegmentTintColor = Theme.Color.surfaceElevated
        hourTypeControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textPrimary], for: .selected)
        hourTypeControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textTertiary], for: .normal)
        hourTypeControl.addTarget(self, action: #selector(hourTypeChanged), for: .valueChanged)
        hourPeriodControl.selectedSegmentIndex = 0
        hourPeriodControl.selectedSegmentTintColor = Theme.Color.surfaceElevated
        hourPeriodControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textPrimary], for: .selected)
        hourPeriodControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textTertiary], for: .normal)
        hourPeriodControl.addTarget(self, action: #selector(hourPeriodChanged), for: .valueChanged)
        hourlyControls.addArrangedSubview(hourTypeControl)
        hourlyControls.addArrangedSubview(hourPeriodControl)
        hourlyControls.isHidden = true
        view.addSubview(hourlyControls)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(RankExtraCell.self, forCellReuseIdentifier: RankExtraCell.reuseID)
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
            modeControl.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            modeControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            modeControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            modeControl.heightAnchor.constraint(equalToConstant: 32),

            periodControl.topAnchor.constraint(equalTo: modeControl.bottomAnchor, constant: 8),
            periodControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 40),
            periodControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -40),
            periodControl.heightAnchor.constraint(equalToConstant: 28),

            hourlyControls.topAnchor.constraint(equalTo: modeControl.bottomAnchor, constant: 8),
            hourlyControls.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 40),
            hourlyControls.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -40),
            hourlyControls.heightAnchor.constraint(equalToConstant: 28),

            tableView.topAnchor.constraint(equalTo: periodControl.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - 数据

    @objc private func modeChanged() {
        mode = modeControl.selectedSegmentIndex
        periodControl.isHidden = mode != 0
        hourlyControls.isHidden = mode != 1
        // 切换时清空另一榜的数据,避免短暂显示错榜。
        guilds = []
        hours = []
        tableView.reloadData()
        load()
    }

    @objc private func periodChanged() {
        guard let value = RankPeriod(rawValue: periodControl.selectedSegmentIndex + 1) else { return }
        period = value
        load()
    }

    @objc private func hourTypeChanged() {
        let all = HourRankType.allCases
        guard all.indices.contains(hourTypeControl.selectedSegmentIndex) else { return }
        hourType = all[hourTypeControl.selectedSegmentIndex]
        load()
    }

    @objc private func hourPeriodChanged() {
        hourCurrent = hourPeriodControl.selectedSegmentIndex == 0
        load()
    }

    @objc private func pullToRefresh() {
        load()
    }

    private func load() {
        guard !isLoading else { return }
        isLoading = true
        requestId += 1
        let currentId = requestId
        updateEmptyState()

        Task {
            do {
                if mode == 0 {
                    let items = try await RankingExtrasService.fetchGuilds(period: period)
                    await MainActor.run {
                        guard currentId == self.requestId else { return }
                        self.isLoading = false
                        self.refreshControl.endRefreshing()
                        self.guilds = items
                        self.tableView.reloadData()
                        self.updateEmptyState()
                    }
                } else {
                    let items = try await RankingExtrasService.fetchHourly(type: hourType,
                                                                           current: hourCurrent)
                    await MainActor.run {
                        guard currentId == self.requestId else { return }
                        self.isLoading = false
                        self.refreshControl.endRefreshing()
                        self.hours = items
                        self.tableView.reloadData()
                        self.updateEmptyState()
                    }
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
        let count = mode == 0 ? guilds.count : hours.count
        if count == 0 {
            emptyLabel.text = "榜单暂无数据"
            emptyLabel.isHidden = false
        } else {
            emptyLabel.isHidden = true
        }
    }
}

extension RankingExtrasViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        mode == 0 ? guilds.count : hours.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: RankExtraCell.reuseID,
                                                for: indexPath)
        guard let cell = cell as? RankExtraCell else { return cell }
        if mode == 0, guilds.indices.contains(indexPath.row) {
            let entry = guilds[indexPath.row]
            cell.configure(rank: entry.rank,
                           name: entry.name,
                           subtitle: "公会",
                           avatar: entry.avatar,
                           score: entry.scoreText)
        } else if hours.indices.contains(indexPath.row) {
            let entry = hours[indexPath.row]
            cell.configure(rank: entry.rank,
                           name: entry.userName,
                           subtitle: entry.directTitle.isEmpty ? entry.hourDate : entry.directTitle,
                           avatar: entry.userAvatar,
                           score: entry.scoreText)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard mode == 1, hours.indices.contains(indexPath.row) else { return }
        let entry = hours[indexPath.row]
        guard !entry.directId.isEmpty else { return }
        let room = RoomViewController(roomId: entry.directId, anchorUserId: entry.userId)
        room.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(room, animated: true)
    }
}

private final class RankExtraCell: UITableViewCell {

    static let reuseID = "RankExtraCell"

    private let rankLabel = UILabel()
    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let scoreLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        rankLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .bold)
        rankLabel.textColor = Theme.Color.textSecondary
        rankLabel.textAlignment = .center
        rankLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(rankLabel)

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

        subtitleLabel.font = Theme.Font.caption
        subtitleLabel.textColor = Theme.Color.textTertiary
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(subtitleLabel)

        scoreLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
        scoreLabel.textColor = Theme.Color.androidAccent
        scoreLabel.textAlignment = .right
        scoreLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(scoreLabel)

        NSLayoutConstraint.activate([
            rankLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            rankLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            rankLabel.widthAnchor.constraint(equalToConstant: 32),

            avatarView.leadingAnchor.constraint(equalTo: rankLabel.trailingAnchor, constant: 6),
            avatarView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 40),
            avatarView.heightAnchor.constraint(equalToConstant: 40),

            nameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: scoreLabel.leadingAnchor, constant: -8),

            subtitleLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 3),
            subtitleLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: scoreLabel.leadingAnchor, constant: -8),

            scoreLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            scoreLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(rank: Int, name: String, subtitle: String, avatar: String?, score: String) {
        rankLabel.text = "\(rank)"
        nameLabel.text = name
        subtitleLabel.text = subtitle
        scoreLabel.text = score
        avatarView.setImage(url: avatar.flatMap(URL.init(string:)))
    }
}
