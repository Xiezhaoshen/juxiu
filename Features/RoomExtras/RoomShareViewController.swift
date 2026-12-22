import UIKit

/// 分享房间给好友(安卓 `ShareFriendActivity`)。
/// 好友列表复用 `friendList`，发送走私信文本，链接为 `juxiulive://room?roomId=...`。
final class RoomShareViewController: BaseViewController {

    private let roomId: String
    private let roomTitle: String
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var friends: [SearchUser] = []
    private var isLoading = false
    private var sending = false

    init(roomId: String, roomTitle: String) {
        self.roomId = roomId
        self.roomTitle = roomTitle
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "分享房间"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "系统分享",
            style: .plain,
            target: self,
            action: #selector(systemShareTapped)
        )
        setupUI()
        load()
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 68
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "sharefriend")
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "暂无可分享的好友"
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

    private var shareText: String {
        let url = "juxiulive://room?roomId=\(roomId)"
        return "我在炬秀直播发现了一个直播间「\(roomTitle)」，快来看看：\(url)"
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

    @objc private func systemShareTapped() {
        let controller = UIActivityViewController(activityItems: [shareText], applicationActivities: nil)
        if let popover = controller.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        present(controller, animated: true)
    }

    @objc private func inviteTapped(_ sender: UIButton) {
        guard !sending, friends.indices.contains(sender.tag) else { return }
        let friend = friends[sender.tag]
        guard !friend.id.isEmpty else { return }
        sending = true
        ChatService.shared.sendText(shareText, to: friend.id) { [weak self] result in
            guard let self else { return }
            DispatchQueue.main.async {
                self.sending = false
                switch result {
                case .success:
                    self.showToast("已分享给 \(friend.nickname)")
                case .failure(let error):
                    self.showError(error)
                }
            }
        }
    }
}

extension RoomShareViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        friends.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "sharefriend", for: indexPath)
        guard friends.indices.contains(indexPath.row) else { return cell }
        let friend = friends[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = friend.nickname
        content.secondaryText = friend.showId.map { "ID \($0)" } ?? friend.signature
        content.textProperties.font = Theme.Font.body
        content.textProperties.color = Theme.Color.textPrimary
        content.secondaryTextProperties.font = Theme.Font.caption
        content.secondaryTextProperties.color = Theme.Color.textTertiary
        cell.contentConfiguration = content
        cell.backgroundColor = .clear

        let button = UIButton(type: .system)
        button.setTitle("分享", for: .normal)
        button.titleLabel?.font = Theme.Font.footnote
        button.setTitleColor(Theme.Color.brand, for: .normal)
        button.tag = indexPath.row
        button.addTarget(self, action: #selector(inviteTapped(_:)), for: .touchUpInside)
        cell.accessoryView = button
        return cell
    }
}
