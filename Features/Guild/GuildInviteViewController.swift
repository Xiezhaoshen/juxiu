import UIKit

/// 邀请好友加入公会。
/// 好友列表:`user/userFollowersFans/friendList`(POST)；
/// 邀请:`union/unionUser/inviteJoinUnion`。
final class GuildInviteViewController: BaseViewController {

    private let unionId: String
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var friends: [SearchUser] = []
    private var invitedIds: Set<String> = []
    private var isLoading = false

    init(unionId: String) {
        self.unionId = unionId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "邀请成员"
        setupUI()
        load()
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 68
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "friend")
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "暂无可邀请的好友"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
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
                let items = try await GuildService.fetchFriends()
                await MainActor.run {
                    self.isLoading = false
                    self.friends = items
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

    @objc private func inviteTapped(_ sender: UIButton) {
        guard friends.indices.contains(sender.tag) else { return }
        let friend = friends[sender.tag]
        guard !friend.id.isEmpty else { return }
        sender.isEnabled = false
        showLoading("邀请中")
        Task {
            do {
                try await GuildService.inviteMember(unionId: unionId, userId: friend.id)
                await MainActor.run {
                    self.hideLoading()
                    self.invitedIds.insert(friend.id)
                    self.showToast("已邀请 \(friend.nickname)")
                    self.tableView.reloadData()
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    sender.isEnabled = true
                    self.showError(error)
                }
            }
        }
    }
}

extension GuildInviteViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        friends.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "friend", for: indexPath)
        guard friends.indices.contains(indexPath.row) else { return cell }
        let friend = friends[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = friend.nickname
        content.secondaryText = friend.showId.map { "ID \($0)" } ?? friend.signature
        content.textProperties.font = Theme.Font.body
        content.textProperties.color = Theme.Color.textPrimary
        content.secondaryTextProperties.font = Theme.Font.caption
        content.secondaryTextProperties.color = Theme.Color.textTertiary
        content.image = nil
        cell.contentConfiguration = content
        cell.backgroundColor = .clear

        let button = UIButton(type: .system)
        let invited = invitedIds.contains(friend.id)
        button.setTitle(invited ? "已邀请" : "邀请", for: .normal)
        button.titleLabel?.font = Theme.Font.footnote
        button.setTitleColor(invited ? Theme.Color.textTertiary : Theme.Color.brand, for: .normal)
        button.isEnabled = !invited
        button.tag = indexPath.row
        button.addTarget(self, action: #selector(inviteTapped(_:)), for: .touchUpInside)
        cell.accessoryView = button
        return cell
    }
}
