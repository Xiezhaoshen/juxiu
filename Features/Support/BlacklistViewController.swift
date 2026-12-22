import UIKit

/// 黑名单(对应 Android `BlackListActivity`)。
///
/// 后端能力只有 `user/userShielding/*` 这一套 HTTP 接口:
/// - 列表:`GET shieldingList`(参数 nickname / pageNum / pageSize)
/// - 解除:`POST remShielding`(参数 shieldingUserId)
///
/// Android 侧 TUIKit 的 IM 黑名单(`V2TIMManager.getFriendshipManager`)
/// 在本项目里没有被业务使用,后端也没有对应的客户端接口;iOS 当前也没有
/// TUIKit,所以这里**不做 IM 黑名单的假实现**,只走真实可用的 HTTP 链路。
final class BlacklistViewController: BaseViewController {

    private let searchBar = UISearchBar()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var users: [BlacklistUser] = []
    private var keyword = ""
    private var page = 1
    private let pageSize = 20
    private var hasMore = true
    private var isLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "黑名单"
        setupUI()
        Task { await loadPage(1, replace: true) }
    }

    // MARK: - 构建

    private func setupUI() {
        searchBar.placeholder = "搜索昵称"
        searchBar.searchBarStyle = .minimal
        searchBar.delegate = self
        searchBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(searchBar)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 68
        tableView.keyboardDismissMode = .onDrag
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(BlacklistCell.self, forCellReuseIdentifier: BlacklistCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "暂无黑名单用户"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            searchBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),

            tableView.topAnchor.constraint(equalTo: searchBar.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        guard !isLoading else {
            refreshControl.endRefreshing()
            return
        }
        Task { await loadPage(1, replace: true) }
    }

    private func loadPage(_ targetPage: Int, replace: Bool) async {
        guard !isLoading else { return }

        guard AuthManager.shared.isLoggedIn else {
            await MainActor.run {
                if replace { users = [] }
                refreshControl.endRefreshing()
                updateEmptyState()
            }
            return
        }

        isLoading = true
        do {
            let result = try await SupportService.fetchBlacklist(
                keyword: keyword,
                page: targetPage,
                pageSize: pageSize
            )
            await MainActor.run {
                isLoading = false
                if replace {
                    users = result.items
                } else {
                    users.append(contentsOf: result.items)
                }
                page = targetPage
                hasMore = result.total > users.count && !result.items.isEmpty
                refreshControl.endRefreshing()
                tableView.reloadData()
                updateEmptyState()
            }
        } catch {
            await MainActor.run {
                isLoading = false
                refreshControl.endRefreshing()
                updateEmptyState()
                showError(error)
            }
        }
    }

    private func loadMoreIfNeeded(at indexPath: IndexPath) {
        guard hasMore, !isLoading, indexPath.row >= users.count - 3 else { return }
        Task { await loadPage(page + 1, replace: false) }
    }

    private func updateEmptyState() {
        if users.isEmpty {
            emptyLabel.text = AuthManager.shared.isLoggedIn ? "暂无黑名单用户" : "登录后查看黑名单"
            emptyLabel.isHidden = false
        } else {
            emptyLabel.isHidden = true
        }
    }

    private func reloadWithCurrentKeyword() {
        page = 1
        hasMore = true
        Task { await loadPage(1, replace: true) }
    }

    // MARK: - 解除拉黑

    private func confirmRemove(_ user: BlacklistUser) {
        let alert = UIAlertController(
            title: "解除拉黑",
            message: "确定将「\(user.nickname)」移出黑名单吗？",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "解除", style: .destructive) { [weak self] _ in
            self?.remove(user)
        })
        present(alert, animated: true)
    }

    private func remove(_ user: BlacklistUser) {
        guard !isLoading else { return }
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }

        isLoading = true
        showLoading("处理中")
        Task {
            do {
                try await SupportService.removeBlacklist(userId: user.userId)
                await MainActor.run {
                    self.isLoading = false
                    self.hideLoading()
                    self.showToast("解除拉黑成功")
                    self.users.removeAll { $0.userId == user.userId }
                    if self.users.isEmpty && self.hasMore {
                        self.page = 1
                        Task { await self.loadPage(1, replace: true) }
                    } else {
                        self.tableView.reloadData()
                        self.updateEmptyState()
                    }
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }
}

// MARK: - 列表

extension BlacklistViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        users.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: BlacklistCell.reuseID, for: indexPath)
        guard let cell = cell as? BlacklistCell, users.indices.contains(indexPath.row) else {
            return cell
        }
        let user = users[indexPath.row]
        cell.configure(with: user) { [weak self] in
            self?.confirmRemove(user)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard users.indices.contains(indexPath.row) else { return }
        let user = users[indexPath.row]
        guard !user.userId.isEmpty else {
            showToast("用户信息无效")
            return
        }
        let controller = UserProfileViewController(userId: user.userId)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        loadMoreIfNeeded(at: indexPath)
    }
}

// MARK: - 搜索

extension BlacklistViewController: UISearchBarDelegate {

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
        keyword = searchBar.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        reloadWithCurrentKeyword()
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty && !keyword.isEmpty {
            keyword = ""
            reloadWithCurrentKeyword()
        }
    }
}

// MARK: - 单元格

private final class BlacklistCell: UITableViewCell {

    static let reuseID = "BlacklistCell"

    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let idLabel = UILabel()
    private let genderLabel = UILabel()
    private let removeButton = UIButton(type: .system)

    private var onRemove: (() -> Void)?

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

        idLabel.font = Theme.Font.caption
        idLabel.textColor = Theme.Color.textTertiary
        idLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(idLabel)

        genderLabel.font = Theme.Font.footnote
        genderLabel.textColor = Theme.Color.textSecondary
        genderLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(genderLabel)

        removeButton.setTitle("解除拉黑", for: .normal)
        removeButton.titleLabel?.font = Theme.Font.caption
        removeButton.setTitleColor(Theme.Color.live, for: .normal)
        removeButton.addTarget(self, action: #selector(removeTapped), for: .touchUpInside)
        removeButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(removeButton)

        NSLayoutConstraint.activate([
            avatarView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            avatarView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 40),
            avatarView.heightAnchor.constraint(equalToConstant: 40),

            nameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: removeButton.leadingAnchor, constant: -8),

            genderLabel.leadingAnchor.constraint(equalTo: nameLabel.trailingAnchor, constant: 6),
            genderLabel.centerYAnchor.constraint(equalTo: nameLabel.centerYAnchor),
            genderLabel.trailingAnchor.constraint(lessThanOrEqualTo: removeButton.leadingAnchor, constant: -8),

            idLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            idLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            idLabel.trailingAnchor.constraint(lessThanOrEqualTo: removeButton.leadingAnchor, constant: -8),

            removeButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            removeButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }

    func configure(with user: BlacklistUser, onRemove: @escaping () -> Void) {
        nameLabel.text = user.nickname
        idLabel.text = user.displayId
        genderLabel.text = user.genderSymbol
        avatarView.setImage(url: SupportImageURL.resolve(user.avatar),
                            placeholder: UIImage(systemName: "person.crop.circle.fill"))
        self.onRemove = onRemove
    }

    @objc private func removeTapped() {
        onRemove?()
    }
}
