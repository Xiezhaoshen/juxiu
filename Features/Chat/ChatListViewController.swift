import UIKit

/// 私信会话列表。
///
/// 数据源是腾讯 IM 的本地会话缓存,不是后端 `message/*` 接口。
/// 安卓端这块由 TUIKit 的 `TUIConversationListController` 负责,
/// iOS 这里用原生列表 + 原始 IM API,避免再引一整套 TUIKit 依赖。
final class ChatListViewController: BaseViewController {

    private let service = ChatService.shared
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var conversations: [PrivateChatConversation] = []
    private var lastError: Error?
    private var isLoading = false
    private var conversationObserver: UUID?

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "私信"
        setupUI()
        service.start()
        conversationObserver = service.addConversationObserver({ [weak self] in
            self?.reloadIfVisible()
        })
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    deinit {
        if let observer = conversationObserver {
            service.removeConversationObserver(observer)
        }
    }

    // MARK: - UI

    private func setupUI() {
        let background = Theme.androidBackground()
        background.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(background)
        NSLayoutConstraint.activate([
            background.topAnchor.constraint(equalTo: view.topAnchor),
            background.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            background.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            background.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 84
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(PrivateChatConversationCell.self,
                           forCellReuseIdentifier: PrivateChatConversationCell.reuseID)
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
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, multiplier: 0.8)
        ])
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        reload()
    }

    private func reloadIfVisible() {
        guard isViewLoaded, view.window != nil else { return }
        reload()
    }

    private func reload() {
        guard AuthManager.shared.isLoggedIn else {
            conversations = []
            lastError = nil
            isLoading = false
            refreshControl.endRefreshing()
            tableView.reloadData()
            updateEmptyState()
            return
        }

        service.start()
        isLoading = true
        updateEmptyState()

        service.loadConversations(completion: { [weak self] result in
            guard let self else { return }
            self.isLoading = false
            self.refreshControl.endRefreshing()
            switch result {
            case .success(let items):
                self.conversations = items
                self.lastError = nil
            case .failure(let error):
                self.lastError = error
                if !self.conversations.isEmpty {
                    self.showError(error)
                }
            }
            self.tableView.reloadData()
            self.updateEmptyState()
        })
    }

    private func updateEmptyState() {
        if !AuthManager.shared.isLoggedIn {
            emptyLabel.text = "登录后查看私信"
            emptyLabel.isHidden = false
            return
        }
        if !conversations.isEmpty {
            emptyLabel.isHidden = true
            return
        }
        if isLoading {
            emptyLabel.text = "加载中…"
        } else if let lastError {
            emptyLabel.text = (lastError as? LocalizedError)?.errorDescription ?? lastError.localizedDescription
        } else {
            emptyLabel.text = "还没有私信\n在直播间点用户卡片上的「私信」就能开始聊天"
        }
        emptyLabel.isHidden = false
    }
}

// MARK: - 列表代理

extension ChatListViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        conversations.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(
            withIdentifier: PrivateChatConversationCell.reuseID,
            for: indexPath
        )
        if let cell = cell as? PrivateChatConversationCell,
           conversations.indices.contains(indexPath.row) {
            cell.configure(with: conversations[indexPath.row])
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard conversations.indices.contains(indexPath.row) else { return }
        let conversation = conversations[indexPath.row]
        guard !conversation.peerId.isEmpty else { return }

        let detail = ChatDetailViewController(peerId: conversation.peerId,
                                              peerName: conversation.title,
                                              peerAvatar: conversation.avatarURL)
        detail.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(detail, animated: true)
    }
}

// MARK: - 会话单元格

private final class PrivateChatConversationCell: UITableViewCell {

    static let reuseID = "PrivateChatConversationCell"

    private let card = UIView()
    private let avatarView = UIImageView()
    private let titleLabel = UILabel()
    private let previewLabel = UILabel()
    private let timeLabel = UILabel()
    private let unreadLabel = UILabel()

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

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 22
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(avatarView)

        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(titleLabel)

        previewLabel.font = Theme.Font.footnote
        previewLabel.textColor = Theme.Color.textTertiary
        previewLabel.lineBreakMode = .byTruncatingTail
        previewLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(previewLabel)

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary
        timeLabel.textAlignment = .right
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(timeLabel)

        unreadLabel.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        unreadLabel.textColor = .white
        unreadLabel.backgroundColor = Theme.Color.brand
        unreadLabel.textAlignment = .center
        unreadLabel.layer.cornerRadius = 9
        unreadLabel.layer.masksToBounds = true
        unreadLabel.isHidden = true
        unreadLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(unreadLabel)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),

            avatarView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            avatarView.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 44),
            avatarView.heightAnchor.constraint(equalToConstant: 44),

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: timeLabel.leadingAnchor, constant: -8),

            previewLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 5),
            previewLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            previewLabel.trailingAnchor.constraint(equalTo: unreadLabel.leadingAnchor, constant: -8),

            timeLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            timeLabel.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            timeLabel.widthAnchor.constraint(equalToConstant: 72),

            unreadLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            unreadLabel.centerYAnchor.constraint(equalTo: previewLabel.centerYAnchor),
            unreadLabel.heightAnchor.constraint(equalToConstant: 18),
            unreadLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 18)
        ])
    }

    func configure(with conversation: PrivateChatConversation) {
        titleLabel.text = conversation.title
        previewLabel.text = conversation.lastMessage
        timeLabel.text = conversation.lastDate.map { ChatTimeFormatter.display($0) } ?? ""
        avatarView.setImage(url: conversation.avatarURL.flatMap(URL.init(string:)))

        if conversation.unreadCount > 0 {
            unreadLabel.text = conversation.unreadCount > 99 ? "99+" : "\(conversation.unreadCount)"
            unreadLabel.isHidden = false
        } else {
            unreadLabel.text = nil
            unreadLabel.isHidden = true
        }
    }
}
