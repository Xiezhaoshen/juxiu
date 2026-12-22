import UIKit

/// 搜索互关好友。
///
/// 对应 Android `user-lib/activity/SearchFriendsMessageActivity`:
/// - 输入即搜(防抖)
/// - `POST user/userFollowersFans/friendList`,分页 + 关键词
/// - 点击头像进用户主页
///
/// 注意:Android 传的关键词键名是 `name`,但后端 Controller 声明的是
/// `keyword`。这里按后端实际签名传 `keyword`,否则搜索条件会被静默丢弃。
final class SearchFriendsViewController: BaseViewController {

    private let pageSize = SocialRelationsService.defaultPageSize

    private var keyword = ""
    private var items: [SocialUser] = []
    private var page = 1
    private var hasMore = true
    private var isLoading = false
    private var pendingSearch: DispatchWorkItem?
    private var pendingReload = false

    private let searchBar = UISearchBar()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "搜索好友"
        setupUI()
        reloadFromFirstPage()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        pendingSearch?.cancel()
    }

    deinit {
        pendingSearch?.cancel()
    }

    private func setupUI() {
        searchBar.placeholder = "搜索好友昵称 / ID"
        searchBar.searchBarStyle = .minimal
        searchBar.delegate = self
        searchBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(searchBar)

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

        emptyLabel.text = "没有找到好友"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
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
            tableView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        reloadFromFirstPage()
    }

    private func reloadFromFirstPage(force: Bool = false) {
        if isLoading {
            pendingReload = pendingReload || force
            refreshControl.endRefreshing()
            return
        }
        isLoading = true
        let targetKeyword = keyword
        Task { await fetch(page: 1, reset: true, keyword: targetKeyword) }
    }

    private func loadNextPage() {
        guard !isLoading, hasMore else { return }
        isLoading = true
        let targetKeyword = keyword
        Task { await fetch(page: page + 1, reset: false, keyword: targetKeyword) }
    }

    private func fetch(page targetPage: Int, reset: Bool, keyword targetKeyword: String) async {
        do {
            let result = try await SocialRelationsService.searchFriends(
                keyword: targetKeyword,
                page: targetPage,
                pageSize: pageSize
            )
            await MainActor.run {
                self.isLoading = false
                // 输入变化后旧请求可能晚回来,丢弃不匹配的结果。
                guard self.keyword == targetKeyword else {
                    self.refreshControl.endRefreshing()
                    self.consumePendingReloadIfNeeded()
                    return
                }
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
                self.consumePendingReloadIfNeeded()
            }
        } catch {
            await MainActor.run {
                self.isLoading = false
                self.refreshControl.endRefreshing()
                self.emptyLabel.isHidden = !self.items.isEmpty
                self.showError(error)
                self.consumePendingReloadIfNeeded()
            }
        }
    }

    private func consumePendingReloadIfNeeded() {
        guard pendingReload else { return }
        pendingReload = false
        reloadFromFirstPage()
    }

    private func scheduleSearch(_ text: String) {
        pendingSearch?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.keyword = trimmed
            self.reloadFromFirstPage(force: true)
        }
        pendingSearch = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func subtitle(for user: SocialUser) -> String {
        var parts: [String] = []
        if let signature = user.signature, !signature.isEmpty {
            parts.append(signature)
        }
        if let showId = user.showId, !showId.isEmpty {
            parts.append("ID \(showId)")
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - 搜索栏

extension SearchFriendsViewController: UISearchBarDelegate {

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        scheduleSearch(searchText)
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        pendingSearch?.cancel()
        searchBar.resignFirstResponder()
        keyword = (searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        reloadFromFirstPage(force: true)
    }

    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        pendingSearch?.cancel()
        searchBar.text = nil
        searchBar.resignFirstResponder()
        keyword = ""
        reloadFromFirstPage(force: true)
    }
}

// MARK: - 列表

extension SearchFriendsViewController: UITableViewDataSource, UITableViewDelegate {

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
        cell.configure(user: user, subtitle: subtitle(for: user), actionTitle: nil)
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
