import UIKit

/// 房间人员面板:观众列表 + 贡献榜,一个弹层两个 Tab。
///
/// 为什么合在一个弹层:秀场产品里「谁在看」和「谁送得多」是同一类信息,
/// 用户点开时的意图是「看看都有谁」。分成两个入口反而让顶部按钮越堆越多。
///
/// 数据的两个来源:
/// - 观众:`direct/directSeeding/viewsList`
/// - 榜单:`ranking/ranking/directRankList`(按 `type` 区分贡献/财富/魅力)
final class RoomPeopleSheet: UIView {

    private enum Tab: Int, CaseIterable {
        case viewers
        case rank

        var title: String {
            switch self {
            case .viewers: return "观众"
            case .rank: return "贡献榜"
            }
        }
    }

    private let dimView = UIView()
    private let panel = UIView()
    private let segmented = UISegmentedControl(items: Tab.allCases.map(\.title))
    private let closeButton = UIButton(type: .system)
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let emptyLabel = UILabel()
    private let loadingIndicator = UIActivityIndicatorView(style: .medium)

    private let roomId: String
    private var currentTab: Tab = .viewers
    private var viewers: [RoomViewer] = []
    private var rankTable: RankTable = RankTable(rawEntries: [])
    private var loadedTabs: Set<Tab> = []

    /// 点击某个用户
    var onSelectUser: ((_ userId: String, _ nickname: String, _ avatar: String?) -> Void)?

    init(roomId: String) {
        self.roomId = roomId
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 构建

    private func setup() {
        backgroundColor = .clear

        dimView.backgroundColor = Theme.Color.scrim(0.4)
        dimView.alpha = 0
        dimView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dimView)
        dimView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(dismiss)))

        panel.backgroundColor = Theme.Color.surface
        panel.layer.cornerRadius = 16
        panel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        panel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(panel)

        segmented.selectedSegmentIndex = 0
        segmented.selectedSegmentTintColor = Theme.Color.brand
        segmented.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        segmented.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        segmented.addTarget(self, action: #selector(tabChanged), for: .valueChanged)
        segmented.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(segmented)

        closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        closeButton.tintColor = Theme.Color.textSecondary
        closeButton.addTarget(self, action: #selector(dismiss), for: .touchUpInside)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(closeButton)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 56
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "people")
        tableView.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(tableView)

        emptyLabel.text = "还没有人"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(emptyLabel)

        loadingIndicator.color = Theme.Color.textSecondary
        loadingIndicator.hidesWhenStopped = true
        loadingIndicator.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(loadingIndicator)

        NSLayoutConstraint.activate([
            dimView.topAnchor.constraint(equalTo: topAnchor),
            dimView.leadingAnchor.constraint(equalTo: leadingAnchor),
            dimView.trailingAnchor.constraint(equalTo: trailingAnchor),
            dimView.bottomAnchor.constraint(equalTo: bottomAnchor),

            panel.leadingAnchor.constraint(equalTo: leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor),
            panel.heightAnchor.constraint(equalToConstant: 460),

            segmented.topAnchor.constraint(equalTo: panel.topAnchor, constant: 16),
            segmented.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            segmented.widthAnchor.constraint(equalToConstant: 180),
            segmented.heightAnchor.constraint(equalToConstant: 30),

            closeButton.centerYAnchor.constraint(equalTo: segmented.centerYAnchor),
            closeButton.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),

            tableView.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: panel.safeAreaLayoutGuide.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: panel.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: tableView.centerYAnchor),

            loadingIndicator.centerXAnchor.constraint(equalTo: panel.centerXAnchor),
            loadingIndicator.centerYAnchor.constraint(equalTo: tableView.centerYAnchor)
        ])
    }

    // MARK: - 展示

    func present(in host: UIView) {
        frame = host.bounds
        host.addSubview(self)

        panel.transform = CGAffineTransform(translationX: 0, y: 460)
        UIView.animate(withDuration: 0.24) {
            self.dimView.alpha = 1
            self.panel.transform = .identity
        }

        load(tab: .viewers)
    }

    @objc func dismiss() {
        UIView.animate(withDuration: 0.2, animations: {
            self.dimView.alpha = 0
            self.panel.transform = CGAffineTransform(translationX: 0, y: 460)
        }, completion: { _ in
            self.removeFromSuperview()
        })
    }

    @objc private func tabChanged() {
        guard let tab = Tab(rawValue: segmented.selectedSegmentIndex) else { return }
        currentTab = tab
        tableView.reloadData()
        emptyLabel.isHidden = true
        load(tab: tab)
    }

    // MARK: - 数据

    /// 每个 Tab **只拉一次**。观众列表靠心跳变化,频繁重拉没有意义;
    /// 榜单同理。用户想看最新数据时关掉重开即可。
    private func load(tab: Tab) {
        guard !loadedTabs.contains(tab) else {
            updateEmptyState()
            return
        }

        loadingIndicator.startAnimating()
        emptyLabel.isHidden = true

        Task {
            do {
                switch tab {
                case .viewers:
                    let payload = try await APIClient.shared.request(
                        Endpoint(
                            path: API.Live.viewers,
                            parameters: Endpoint.params(
                                // 后端签名 `viewsList(directSeedingId, searchData, pageNum, pageSize)`
                                ("directSeedingId", roomId),
                                ("pageNum", 1),
                                ("pageSize", 100)
                            )
                        ),
                        as: JSONArrayPayload.self
                    )
                    let list = payload.items.map(RoomViewer.init)
                        .sorted { $0.sortWeight < $1.sortWeight }

                    await MainActor.run {
                        self.viewers = list
                        self.finishLoading(tab: tab)
                    }

                case .rank:
                    let payload = try await APIClient.shared.request(
                        Endpoint(
                            path: "ranking/ranking/directRankList", method: .get,
                            parameters: Endpoint.params(
                                ("directId", roomId),
                                ("type", RankTable.Kind.contribution.serverType),
                                ("pageNum", 1),
                                ("pageSize", 50)
                            )
                        ),
                        as: JSONArrayPayload.self
                    )
                    let table = RankTable(rawEntries: payload.items.map(RankEntry.init))

                    await MainActor.run {
                        self.rankTable = table
                        self.finishLoading(tab: tab)
                    }
                }
            } catch {
                Log.warn("人员面板加载失败:\((error as? LocalizedError)?.errorDescription ?? "")")
                await MainActor.run {
                    self.loadingIndicator.stopAnimating()
                    self.emptyLabel.text = "加载失败"
                    self.emptyLabel.isHidden = false
                }
            }
        }
    }

    private func finishLoading(tab: Tab) {
        loadedTabs.insert(tab)
        loadingIndicator.stopAnimating()
        tableView.reloadData()
        updateEmptyState()
    }

    private func updateEmptyState() {
        let isEmpty: Bool
        switch currentTab {
        case .viewers: isEmpty = viewers.isEmpty
        case .rank: isEmpty = rankTable.isEmpty
        }
        emptyLabel.text = "还没有人"
        emptyLabel.isHidden = !isEmpty
    }

    // MARK: - 行数据

    private struct Row {
        let userId: String
        let nickname: String
        let avatar: String?
        /// 左侧:名次或身份角标
        let leading: String?
        /// 右侧:分值或身份
        let trailing: String?
        let highlight: Bool
    }

    private var rows: [Row] {
        switch currentTab {
        case .viewers:
            return viewers.map { viewer in
                Row(userId: viewer.userId,
                    nickname: viewer.nickname,
                    avatar: viewer.avatar,
                    leading: viewer.role.title,
                    trailing: viewer.isOnSeat ? "麦上" : nil,
                    highlight: viewer.role != .audience)
            }

        case .rank:
            return rankTable.entries.map { entry in
                Row(userId: entry.userId,
                    nickname: entry.nickname,
                    avatar: entry.avatar,
                    leading: entry.rank.map { "\($0)" },
                    trailing: entry.scoreText,
                    highlight: (entry.rank ?? 99) <= 3)
            }
        }
    }
}

// MARK: - 列表

extension RoomPeopleSheet: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "people", for: indexPath)
        let row = rows[indexPath.row]

        cell.backgroundColor = .clear
        cell.selectionStyle = .default
        cell.imageView?.setImage(url: row.avatar.flatMap(URL.init(string:)))

        var config = cell.defaultContentConfiguration()
        config.text = row.nickname
        config.textProperties.color = Theme.Color.textPrimary
        config.textProperties.font = Theme.Font.body

        if let trailing = row.trailing {
            config.secondaryText = trailing
            config.secondaryTextProperties.color = row.highlight ? Theme.Color.gold : Theme.Color.textTertiary
        }

        cell.contentConfiguration = config

        // 左侧名次 / 身份角标用 accessory 位不合适,简单起见放在 text 前缀
        if let leading = row.leading, currentTab == .rank {
            config.text = "\(leading).  \(row.nickname)"
            cell.contentConfiguration = config
        }

        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let row = rows[indexPath.row]
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.onSelectUser?(row.userId, row.nickname, row.avatar)
        }
    }
}
