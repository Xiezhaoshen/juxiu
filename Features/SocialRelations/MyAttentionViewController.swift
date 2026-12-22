import UIKit

/// 我的关注 / 我的粉丝(也可查看他人主页的关注/粉丝)。
///
/// 对应 Android `user-lib/activity/MyAttentionActivity`:
/// - `type == 1` → `attentionList`(关注)
/// - `type == 2` → `fansList`(粉丝)
/// - 只有看自己的列表才显示关注按钮(Android `isShowButton`)
/// - 在自己的「关注」列表里取消关注后,该行会从列表移除
final class MyAttentionViewController: BaseViewController {

    private let mode: SocialAttentionMode
    private let ownerUserId: String
    private let pageSize = SocialRelationsService.defaultPageSize

    private var items: [SocialUser] = []
    private var page = 1
    private var hasMore = true
    private var isLoading = false

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var currentUserId: String {
        AuthManager.shared.currentUser?.id ?? ""
    }

    private var isOwnList: Bool {
        !currentUserId.isEmpty && ownerUserId == currentUserId
    }

    init(mode: SocialAttentionMode, ownerUserId: String) {
        self.mode = mode
        self.ownerUserId = ownerUserId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        switch mode {
        case .following:
            title = isOwnList ? "我的关注" : "TA的关注"
        case .fans:
            title = isOwnList ? "我的粉丝" : "TA的粉丝"
        }
        setupUI()
        reloadFromFirstPage()
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorColor = Theme.Color.separator
        tableView.separatorInset = UIEdgeInsets(top: 0, left: 74, bottom: 0, right: 0)
        tableView.rowHeight = 74
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(SocialUserCell.self, forCellReuseIdentifier: SocialUserCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "暂无数据"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        reloadFromFirstPage()
    }

    private func reloadFromFirstPage() {
        guard !isLoading else {
            refreshControl.endRefreshing()
            return
        }
        isLoading = true
        Task { await fetch(page: 1, reset: true) }
    }

    private func loadNextPage() {
        guard !isLoading, hasMore else { return }
        isLoading = true
        Task { await fetch(page: page + 1, reset: false) }
    }

    private func fetch(page targetPage: Int, reset: Bool) async {
        do {
            let result = try await SocialRelationsService.fetchAttention(
                mode: mode,
                ownerUserId: ownerUserId,
                page: targetPage,
                pageSize: pageSize
            )
            await MainActor.run {
                self.isLoading = false
                if reset {
                    self.items = result.items
                } else {
                    self.items.append(contentsOf: result.items)
                }
                self.page = targetPage
                self.hasMore = result.total > self.items.count || result.items.count >= self.pageSize
                self.refreshControl.endRefreshing()
                self.tableView.reloadData()
                self.emptyLabel.isHidden = !self.items.isEmpty
            }
        } catch {
            await MainActor.run {
                self.isLoading = false
                self.refreshControl.endRefreshing()
                self.emptyLabel.isHidden = !self.items.isEmpty
                self.showError(error)
            }
        }
    }

    // MARK: - 关注

    private func toggleFollow(user: SocialUser) {
        guard !user.id.isEmpty else { return }
        let currentlyFollowing = user.isFollowing

        Task {
            do {
                let following = try await SocialService.toggleFollow(
                    userId: user.id,
                    currentlyFollowing: currentlyFollowing
                )
                await MainActor.run {
                    self.applyFollow(userId: user.id, following: following)
                }
            } catch {
                await MainActor.run {
                    self.showError(error)
                }
            }
        }
    }

    private func applyFollow(userId: String, following: Bool) {
        guard let index = items.firstIndex(where: { $0.id == userId }) else { return }

        // Android:自己「关注」列表里取消关注后直接移除该行。
        if mode == .following, isOwnList, !following {
            items.remove(at: index)
            tableView.reloadData()
            emptyLabel.isHidden = !items.isEmpty
            return
        }

        items[index].setFollowing(following)
        tableView.reloadRows(at: [IndexPath(row: index, section: 0)], with: .none)
    }
}

// MARK: - 列表

extension MyAttentionViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: SocialUserCell.reuseID,
                                                 for: indexPath)
        guard let cell = cell as? SocialUserCell, items.indices.contains(indexPath.row) else {
            return cell
        }
        let user = items[indexPath.row]
        cell.configure(
            user: user,
            actionTitle: isOwnList ? user.followButtonTitle : nil,
            actionIsPrimary: !user.isFollowing
        )
        cell.onAction = { [weak self] in
            self?.toggleFollow(user: user)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard items.indices.contains(indexPath.row) else { return }
        let user = items[indexPath.row]
        guard !user.id.isEmpty else { return }
        let controller = UserProfileViewController(userId: user.id)
        navigationController?.pushViewController(controller, animated: true)
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        if indexPath.row >= items.count - 3 {
            loadNextPage()
        }
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath)
        -> UISwipeActionsConfiguration? {
        guard isOwnList, items.indices.contains(indexPath.row) else { return nil }
        let user = items[indexPath.row]
        guard !user.id.isEmpty else { return nil }
        let action = UIContextualAction(style: .normal, title: "备注") { [weak self] _, _, completion in
            self?.promptRemark(for: user)
            completion(true)
        }
        action.backgroundColor = Theme.Color.surfaceElevated
        return UISwipeActionsConfiguration(actions: [action])
    }

    private func promptRemark(for user: SocialUser) {
        let alert = UIAlertController(title: "设置备注",
                                      message: user.nickname,
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "备注名"
            field.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let descr = (alert?.textFields?.first?.text ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            self.showLoading("保存中")
            Task {
                do {
                    try await UserExtendService.setRemark(followUserId: user.id, descr: descr)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("备注已保存")
                        self.reloadFromFirstPage()
                    }
                } catch {
                    await MainActor.run {
                        self.hideLoading()
                        self.showError(error)
                    }
                }
            }
        })
        present(alert, animated: true)
    }
}
