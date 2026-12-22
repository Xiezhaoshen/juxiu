import UIKit

/// 直播间拉黑用户列表(`user/userShielding/directShieldingList`)。
/// 解除复用 `user/userShielding/remShielding`。
final class RoomShieldingListViewController: BaseViewController {

    private let roomId: String
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var users: [JSONObject] = []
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
        title = "房间拉黑"
        setupUI()
        load()
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "shielding")
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "房间还没有拉黑用户"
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
                let items = try await UserExtendService.fetchDirectShielding(roomId: roomId)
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

    @objc private func removeTapped(_ sender: UIButton) {
        guard !isMutating, users.indices.contains(sender.tag) else { return }
        let user = users[sender.tag]
        let userId = user.string("id", "userId", "shieldingUserId") ?? ""
        guard !userId.isEmpty else {
            showToast("缺少用户 ID")
            return
        }
        isMutating = true
        showLoading("解除中")
        Task {
            do {
                try await SupportService.removeBlacklist(userId: userId)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("已解除拉黑")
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
    }
}

extension RoomShieldingListViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        users.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "shielding", for: indexPath)
        guard users.indices.contains(indexPath.row) else { return cell }
        let user = users[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = user.string("nickname", "nickName", "userName") ?? "用户"
        content.secondaryText = user.string("showId").map { "ID: \($0)" }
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
        button.addTarget(self, action: #selector(removeTapped(_:)), for: .touchUpInside)
        cell.accessoryView = button
        return cell
    }
}
