import UIKit

/// 消息中心。
///
/// 三个 Tab 对应三个接口,字段结构不同但展示一致,所以共用一个列表。
///
/// 与 Android `MessageFragment` 的差异:Android 把「会话 / 互动 / 系统」做成三个
/// 独立的 Fragment 各自请求,切 Tab 会重新拉。这里切回已加载的 Tab 用缓存,
/// 并提供手动下拉刷新 —— 消息页的流量很小,没必要每次切换都打一次接口。
final class MessageViewController: BaseViewController {

    private let segmented = UISegmentedControl(items: MessageCategory.allCases.map(\.title))
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var current: MessageCategory = .interaction
    private var cache: [MessageCategory: [MessageItem]] = [:]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "消息中心"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "全部已读", style: .plain, target: self, action: #selector(markAllReadTapped)
        )
        setupUI()
        Task { await load(category: .interaction) }
    }

    @objc private func markAllReadTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }

        showLoading("处理中")
        Task {
            do {
                try await MessageService.markAllRead()
                await MainActor.run {
                    self.hideLoading()
                    self.showToast("已全部标记为已读")
                    Task { await self.load(category: self.current) }
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 从聊天页回来时,未读数可能变了
        Task { await load(category: current) }
    }

    private func setupUI() {
        // 安卓「消息中心」是深绿渐变背景
        let background = Theme.androidBackground()
        background.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(background)
        NSLayoutConstraint.activate([
            background.topAnchor.constraint(equalTo: view.topAnchor),
            background.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            background.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            background.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        segmented.selectedSegmentIndex = 0
        segmented.selectedSegmentTintColor = Theme.Color.brand
        segmented.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        segmented.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        segmented.addTarget(self, action: #selector(categoryChanged), for: .valueChanged)
        segmented.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmented)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 68
        tableView.dataSource = self
        tableView.register(MessageCell.self, forCellReuseIdentifier: MessageCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "暂无消息"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            segmented.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            segmented.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            segmented.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            segmented.heightAnchor.constraint(equalToConstant: 32),

            tableView.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        Task { await load(category: current) }
    }

    @objc private func categoryChanged() {
        guard let category = MessageCategory(rawValue: segmented.selectedSegmentIndex) else { return }
        current = category
        tableView.reloadData()
        updateEmptyState()

        // 已加载过的 Tab 直接用缓存,不必再打接口
        if cache[category] == nil {
            Task { await load(category: category) }
        }
    }

    private func load(category: MessageCategory) async {
        guard AuthManager.shared.isLoggedIn else {
            await MainActor.run {
                refreshControl.endRefreshing()
                // 未登录时也要给出提示。原来这里直接 return，
                // 结果是整页空白 —— 用户以为坏了，其实只是没登录。
                updateEmptyState()
            }
            return
        }

        do {
            let items = try await MessageService.fetch(category: category)
            await MainActor.run {
                cache[category] = items
                refreshControl.endRefreshing()
                // 只有当用户还停留在这个 Tab 时才刷 UI
                if category == current {
                    tableView.reloadData()
                    updateEmptyState()
                }
            }
        } catch {
            await MainActor.run {
                refreshControl.endRefreshing()
                updateEmptyState()
                showError(error)
            }
        }
    }

    private func updateEmptyState() {
        let count = cache[current]?.count ?? 0
        if count > 0 {
            emptyLabel.isHidden = true
            return
        }
        // 「没有消息」和「没登录」是两件事，文案要分开，
        // 否则用户会以为消息被清空了。
        emptyLabel.text = AuthManager.shared.isLoggedIn ? "暂无消息" : "登录后查看消息"
        emptyLabel.isHidden = false
    }
}

// MARK: - 列表

extension MessageViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        cache[current]?.count ?? 0
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: MessageCell.reuseID, for: indexPath)
        guard let cell = cell as? MessageCell,
              let items = cache[current], items.indices.contains(indexPath.row) else {
            return cell
        }
        cell.configure(with: items[indexPath.row])
        return cell
    }
}

// MARK: - 单元格

private final class MessageCell: UITableViewCell {

    static let reuseID = "MessageCell"

    private let avatarView = UIImageView()
    private let titleLabel = UILabel()
    private let contentLabel = UILabel()
    private let timeLabel = UILabel()
    private let dotView = UIView()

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

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 20
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(avatarView)

        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        contentLabel.font = Theme.Font.caption
        contentLabel.textColor = Theme.Color.textTertiary
        contentLabel.lineBreakMode = .byTruncatingTail
        contentLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(contentLabel)

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary
        timeLabel.textAlignment = .right
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(timeLabel)

        dotView.backgroundColor = Theme.Color.live
        dotView.layer.cornerRadius = 4
        dotView.isHidden = true
        dotView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(dotView)

        NSLayoutConstraint.activate([
            avatarView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            avatarView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 40),
            avatarView.heightAnchor.constraint(equalToConstant: 40),

            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: timeLabel.leadingAnchor, constant: -8),

            contentLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            contentLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            contentLabel.trailingAnchor.constraint(equalTo: timeLabel.leadingAnchor, constant: -8),

            timeLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            timeLabel.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),

            dotView.centerXAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: -2),
            dotView.centerYAnchor.constraint(equalTo: avatarView.topAnchor, constant: 4),
            dotView.widthAnchor.constraint(equalToConstant: 8),
            dotView.heightAnchor.constraint(equalToConstant: 8)
        ])
    }

    func configure(with item: MessageItem) {
        titleLabel.text = item.title
        contentLabel.text = item.content
        timeLabel.text = item.displayTime()
        avatarView.setImage(url: item.avatar.flatMap(URL.init(string:)))
        dotView.isHidden = item.isRead
    }
}
