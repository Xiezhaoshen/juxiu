import UIKit

/// 消息中心。
///
/// 顶部的四个入口:私信 / 系统消息 / 互动消息 / 平台客服。
/// 后三个走 HTTP 接口,私信走腾讯 IM 的会话列表(`Features/Chat`)。
///
/// 与 Android `MessageFragment` 的差异:Android 把「会话 / 互动 / 系统」做成三个
/// 独立的 Fragment 各自请求,切 Tab 会重新拉。这里切回已加载的 Tab 用缓存,
/// 并提供手动下拉刷新 —— 消息页的流量很小,没必要每次切换都打一次接口。
final class MessageViewController: BaseViewController {

    /// 安卓顶部的三宫格入口(系统消息 / 互动消息 / 平台客服)。
    /// 取代原来的分段控件 —— 安卓没有分段控件。
    private lazy var entryCard = makeEntryCard()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var current: MessageCategory = .interaction
    private var cache: [MessageCategory: [MessageItem]] = [:]
    private var pages: [MessageCategory: Int] = [:]
    private var hasMore: [MessageCategory: Bool] = [:]
    private var loadingMoreCategories: Set<MessageCategory> = []

    override func viewDidLoad() {
        super.viewDidLoad()
        // 只改导航栏标题,不要动 self.title ——
        // self.title 会同时覆盖 TabBarItem 的文字,把底部「消息」变成「消息中心」。
        navigationItem.title = "消息中心"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "全部已读", style: .plain, target: self, action: #selector(markAllReadTapped)
        )
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            image: UIImage(systemName: "magnifyingglass"),
            style: .plain,
            target: self,
            action: #selector(openFriendSearch)
        )
        setupUI()
        Task { await load(category: .interaction) }
    }

    @objc private func openFriendSearch() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let controller = SearchFriendsViewController()
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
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

        view.addSubview(entryCard)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 68
        tableView.dataSource = self
        tableView.delegate = self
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
            entryCard.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            entryCard.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            entryCard.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            entryCard.heightAnchor.constraint(equalToConstant: 118),

            tableView.topAnchor.constraint(equalTo: entryCard.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - 三宫格

    private func makeEntryCard() -> UIView {
        let card = UIView()
        // 关键:手动约束的视图必须关掉 autoresizing 掩码,
        // 否则系统会额外生成一套约束把我的约束顶掉,结果尺寸塌成 0(整块不显示)。
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = UIColor(hex: 0x0C2A1D)
        card.layer.cornerRadius = 12

        let entries: [(String, String, UInt32, Selector)] = [
            ("私信", "envelope.fill", 0x7FE8C0, #selector(openPrivateChat)),
            ("系统消息", "bell.fill", 0xFFB86B, #selector(openSystem)),
            ("互动消息", "bubble.left.fill", 0xFF9FB2, #selector(openInteraction)),
            ("公会消息", "person.2.fill", 0xC9A8FF, #selector(openGuild)),
            ("平台客服", "headphones", 0x8FB8FF, #selector(openCustomerService))
        ]

        let row = UIStackView()
        row.axis = .horizontal
        row.distribution = .fillEqually
        row.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(row)

        for (title, icon, color, action) in entries {
            let item = UIButton(type: .custom)
            item.addTarget(self, action: action, for: .touchUpInside)

            let circle = UIView()
            circle.backgroundColor = UIColor(hex: color)
            circle.layer.cornerRadius = 26
            circle.isUserInteractionEnabled = false
            circle.translatesAutoresizingMaskIntoConstraints = false
            item.addSubview(circle)

            let iconView = UIImageView(image: UIImage(systemName: icon))
            iconView.tintColor = .white
            iconView.contentMode = .scaleAspectFit
            iconView.translatesAutoresizingMaskIntoConstraints = false
            circle.addSubview(iconView)

            let label = UILabel()
            label.text = title
            label.font = Theme.Font.body
            label.textColor = .white
            label.textAlignment = .center
            label.isUserInteractionEnabled = false
            label.translatesAutoresizingMaskIntoConstraints = false
            item.addSubview(label)

            NSLayoutConstraint.activate([
                circle.topAnchor.constraint(equalTo: item.topAnchor, constant: 18),
                circle.centerXAnchor.constraint(equalTo: item.centerXAnchor),
                circle.widthAnchor.constraint(equalToConstant: 52),
                circle.heightAnchor.constraint(equalToConstant: 52),

                iconView.centerXAnchor.constraint(equalTo: circle.centerXAnchor),
                iconView.centerYAnchor.constraint(equalTo: circle.centerYAnchor),
                iconView.widthAnchor.constraint(equalToConstant: 24),
                iconView.heightAnchor.constraint(equalToConstant: 24),

                label.topAnchor.constraint(equalTo: circle.bottomAnchor, constant: 8),
                label.leadingAnchor.constraint(equalTo: item.leadingAnchor),
                label.trailingAnchor.constraint(equalTo: item.trailingAnchor)
            ])
            row.addArrangedSubview(item)
        }

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: card.topAnchor),
            row.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            row.bottomAnchor.constraint(equalTo: card.bottomAnchor)
        ])
        return card
    }

    @objc private func openSystem() {
        // 使用 Android 同款独立系统消息页:支持分页、详情与跳转
        let controller = SystemMessageListViewController(msgType: 0)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func openPrivateChat() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let chatList = ChatListViewController()
        chatList.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(chatList, animated: true)
    }

    @objc private func openInteraction() {
        let sheet = UIAlertController(title: "互动消息", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "全部互动", style: .default) { [weak self] _ in
            self?.switchCategory(.interaction)
        })
        sheet.addAction(UIAlertAction(title: "收到的赞", style: .default) { [weak self] _ in
            self?.openSegment(.likes)
        })
        sheet.addAction(UIAlertAction(title: "收到评论", style: .default) { [weak self] _ in
            self?.openSegment(.comments)
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        present(sheet, animated: true)
    }

    private func openSegment(_ kind: MessageSegmentKind) {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let controller = MessageSegmentsViewController(kind: kind)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func openGuild() {
        let controller = SystemMessageListViewController(msgType: 6)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    private func switchCategory(_ category: MessageCategory) {
        guard category != current else {
            tableView.reloadData()
            updateEmptyState()
            return
        }
        current = category
        tableView.reloadData()
        updateEmptyState()
        Task { await load(category: category) }
    }

    @objc private func openCustomerService() {
        navigationController?.pushViewController(CustomerServiceViewController(), animated: true)
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        Task { await load(category: current) }
    }


    private func load(category: MessageCategory,
                      page: Int = 1,
                      append: Bool = false) async {
        guard AuthManager.shared.isLoggedIn else {
            await MainActor.run {
                refreshControl.endRefreshing()
                // 未登录时也要给出提示。原来这里直接 return，
                // 结果是整页空白 —— 用户以为坏了，其实只是没登录。
                updateEmptyState()
            }
            return
        }
        if append {
            guard !loadingMoreCategories.contains(category) else { return }
            loadingMoreCategories.insert(category)
        }

        do {
            let result = try await MessageService.fetch(category: category, page: page)
            await MainActor.run {
                var next = append ? (self.cache[category] ?? []) : []
                next.append(contentsOf: result.items)
                self.cache[category] = next
                self.pages[category] = page
                self.hasMore[category] = result.total > next.count
                    || result.items.count >= MessageService.defaultPageSize
                self.loadingMoreCategories.remove(category)
                self.refreshControl.endRefreshing()
                // 只有当用户还停留在这个 Tab 时才刷 UI
                if category == self.current {
                    self.tableView.reloadData()
                    self.updateEmptyState()
                }
            }
        } catch {
            await MainActor.run {
                self.loadingMoreCategories.remove(category)
                self.refreshControl.endRefreshing()
                self.updateEmptyState()
                self.showError(error)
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

// MARK: - 分页与点击

extension MessageViewController: UITableViewDelegate {

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        let items = cache[current] ?? []
        guard indexPath.row >= items.count - 3,
              hasMore[current] != false,
              !loadingMoreCategories.contains(current) else { return }
        let next = (pages[current] ?? 1) + 1
        Task { await load(category: current, page: next, append: true) }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard let items = cache[current], items.indices.contains(indexPath.row) else { return }
        switch current {
        case .interaction:
            openInteractionItem(items[indexPath.row])
        case .system:
            break
        }
    }

    /// 对齐安卓 `InteractionMessageActivity`:
    /// 评论(type 5)进用户主页;赞进动态详情;动态已删除则提示。
    private func openInteractionItem(_ item: MessageItem) {
        if item.type == 5 {
            guard !item.senderId.isEmpty else { return }
            let profile = UserProfileViewController(userId: item.senderId)
            profile.hidesBottomBarWhenPushed = true
            navigationController?.pushViewController(profile, animated: true)
            return
        }
        guard !item.isPostDeleted else {
            showToast("该动态已删除")
            return
        }
        guard let resourceId = item.resourceId, !resourceId.isEmpty else {
            showToast("该动态已删除")
            return
        }
        let detail = DynamicDetailViewController(postId: resourceId)
        detail.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(detail, animated: true)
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
