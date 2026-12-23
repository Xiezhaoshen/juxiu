import UIKit

/// 谁看过我。
///
/// 对应 Android `user-lib/activity/MyVisitorActivity`:
/// - `GET user/userVisitLog/myVisitList`(分页)
/// - 行内展示「在一天内看了你 N 次」、签名、在线状态
/// - 点击头像进用户主页
/// - 点击私信进聊天
///
/// **聊天阻塞**:当前分支没有聊天页 / TUIKit,这里只对「私信」按钮给出
/// 明确的占位提示,不引用任何不存在的聊天类型。接入聊天页后把
/// `openChat(userId:name:)` 里的 TODO 换掉即可。
final class MyVisitorViewController: BaseViewController {

    private let pageSize = SocialRelationsService.defaultPageSize

    private var items: [SocialUser] = []
    private var page = 1
    private var hasMore = true
    private var isLoading = false

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "谁看过我"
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

        emptyLabel.text = "还没有人看过你"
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
            let result = try await SocialRelationsService.fetchVisitors(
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

    // MARK: - 私信

    private func openChat(userId: String, name: String) {
        guard !userId.isEmpty else { return }
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        guard userId != TokenStore.shared.userId else {
            showToast("不能给自己发私信")
            return
        }
        showLoading("检查私信权限")
        Task {
            do {
                let blocked = try await UserExtendService.isChatBlocked(toUserId: userId)
                await MainActor.run {
                    self.hideLoading()
                    if blocked {
                        self.showToast("对方已禁止私信")
                        return
                    }
                    let detail = ChatDetailViewController(peerId: userId,
                                                          peerName: name,
                                                          peerAvatar: nil)
                    detail.hidesBottomBarWhenPushed = true
                    self.navigationController?.pushViewController(detail, animated: true)
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func subtitle(for user: SocialUser) -> String {
        var parts: [String] = []
        if let count = user.visitNum {
            parts.append("在一天内看了你\(count)次")
        }
        if let signature = user.signature, !signature.isEmpty {
            parts.append(signature)
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - 列表

extension MyVisitorViewController: UITableViewDataSource, UITableViewDelegate {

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
            subtitle: subtitle(for: user),
            actionTitle: "私信",
            actionIsPrimary: true
        )
        cell.onAction = { [weak self] in
            self?.openChat(userId: user.id, name: user.nickname)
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
}
