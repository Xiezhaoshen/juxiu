import UIKit

/// 房间禁言用户列表(安卓 `SilenceListActivity`)。
///
/// 列表接口 `direct/directSeeding/bannedDirectList`;
/// 解除禁言复用已有的 `direct/directSeeding/bannedDirect`(type=1, duration=0)。
final class RoomBannedListViewController: BaseViewController {

    private let roomId: String
    private let searchBar = UISearchBar()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var users: [RoomBannedUser] = []
    private var keyword = ""
    private var isLoading = false
    private var isMutating = false

    init(roomId: String) {
        self.roomId = roomId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "禁言用户"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "禁言时长",
            style: .plain,
            target: self,
            action: #selector(durationsTapped)
        )
        setupUI()
        load()
    }

    private func setupUI() {
        searchBar.placeholder = "搜索昵称"
        searchBar.searchBarStyle = .minimal
        searchBar.delegate = self
        searchBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(searchBar)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "banned")
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "没有被禁言的用户"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center

        NSLayoutConstraint.activate([
            searchBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            tableView.topAnchor.constraint(equalTo: searchBar.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    @objc private func pullToRefresh() { load() }

    private func load() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            do {
                let items = try await RoomManageService.fetchBannedUsers(roomId: roomId,
                                                                         nickname: keyword)
                await MainActor.run {
                    self.isLoading = false
                    self.users = items
                    self.refreshControl.endRefreshing()
                    self.tableView.reloadData()
                    self.tableView.backgroundView = items.isEmpty ? self.emptyLabel : nil
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.showError(error)
                }
            }
        }
    }

    @objc private func durationsTapped() {
        showLoading("读取禁言时长")
        Task {
            do {
                let items = try await RoomManageService.fetchBannedDurations()
                await MainActor.run {
                    self.hideLoading()
                    let text = items.isEmpty
                        ? "后台还没有配置禁言时长"
                        : items.map(\.title).joined(separator: "、")
                    let alert = UIAlertController(title: "禁言时长选项",
                                                  message: text,
                                                  preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "知道了", style: .default))
                    self.present(alert, animated: true)
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    @objc private func unmuteTapped(_ sender: UIButton) {
        guard !isMutating, users.indices.contains(sender.tag) else { return }
        let user = users[sender.tag]
        let alert = UIAlertController(title: "解除禁言",
                                      message: "确定解除对「\(user.nickname)」的禁言？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: .default) { [weak self] _ in
            guard let self, !self.isMutating else { return }
            self.isMutating = true
            self.showLoading("处理中")
            Task {
                do {
                    try await SeatService.setUserMuted(roomId: self.roomId,
                                                       targetUserId: user.userId,
                                                       muted: false)
                    await MainActor.run {
                        self.isMutating = false
                        self.hideLoading()
                        self.showToast("已解除禁言")
                        self.load()
                    }
                } catch {
                    await MainActor.run {
                        self.isMutating = false
                        self.hideLoading()
                        self.showError(error)
                    }
                }
            }
        })
        present(alert, animated: true)
    }
}

extension RoomBannedListViewController: UISearchBarDelegate {
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        keyword = (searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        searchBar.resignFirstResponder()
        load()
    }

    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        keyword = ""
        searchBar.text = ""
        searchBar.resignFirstResponder()
        load()
    }
}

extension RoomBannedListViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        users.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "banned", for: indexPath)
        guard users.indices.contains(indexPath.row) else { return cell }
        let user = users[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = user.nickname
        content.secondaryText = [user.showId.map { "ID: \($0)" }, user.bannedTime]
            .compactMap { $0 }
            .joined(separator: " · ")
        content.textProperties.font = Theme.Font.body
        content.textProperties.color = Theme.Color.textPrimary
        content.secondaryTextProperties.font = Theme.Font.caption
        content.secondaryTextProperties.color = Theme.Color.textTertiary
        cell.contentConfiguration = content
        cell.backgroundColor = .clear

        let button = UIButton(type: .system)
        button.setTitle("解除", for: .normal)
        button.titleLabel?.font = Theme.Font.footnote
        button.setTitleColor(Theme.Color.brand, for: .normal)
        button.tag = indexPath.row
        button.addTarget(self, action: #selector(unmuteTapped(_:)), for: .touchUpInside)
        cell.accessoryView = button
        return cell
    }
}
