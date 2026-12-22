import UIKit

/// 房间开黑游戏列表（只读）。
///
/// 后端 `direct/directGame/list` 真实存在。Android RoomMorePop 的「游戏」入口
/// 调用的是 `trigonal/trigonalGame/list`（大转盘、海洋探险等概率玩法），
/// 按合规要求本轮不接入，也没有做任何开局 / 投注 / 抽奖入口。
final class RoomGameListViewController: BaseViewController {

    private var games: [RoomGameItem] = []
    private var requestId = 0

    private let hintLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let notice = RoomExtrasNoticeView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "开黑游戏"
        setupUI()
        guard AuthManager.shared.isLoggedIn else {
            notice.show("请先登录后再查看游戏列表", retryTitle: nil)
            return
        }
        load(showSpinner: true)
    }

    private func setupUI() {
        hintLabel.text = "仅展示房间可用的开黑游戏，不提供开局、投注或抽奖入口。"
        hintLabel.font = Theme.Font.caption
        hintLabel.textColor = Theme.Color.textTertiary
        hintLabel.numberOfLines = 0
        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hintLabel)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(RoomGameCell.self, forCellReuseIdentifier: RoomGameCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        notice.translatesAutoresizingMaskIntoConstraints = false
        notice.isHidden = true
        notice.onRetry = { [weak self] in self?.load(showSpinner: true) }
        view.addSubview(notice)

        NSLayoutConstraint.activate([
            hintLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            hintLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            hintLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            tableView.topAnchor.constraint(equalTo: hintLabel.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            notice.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            notice.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            notice.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])
    }

    @objc private func pullToRefresh() {
        load(showSpinner: false)
    }

    private func load(showSpinner: Bool) {
        guard AuthManager.shared.isLoggedIn else {
            notice.show("请先登录后再查看游戏列表", retryTitle: nil)
            return
        }
        requestId += 1
        let currentRequest = requestId
        if showSpinner { showLoading("加载游戏") }

        Task {
            do {
                let items = try await RoomExtrasService.fetchGames()
                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    self.games = items
                    self.tableView.reloadData()
                    if self.games.isEmpty {
                        self.notice.show("暂无开黑游戏", retryTitle: "刷新")
                    } else {
                        self.notice.hide()
                    }
                }
            } catch {
                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    self.showError(error)
                    let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    self.notice.show("加载游戏失败：\(message)")
                }
            }
        }
    }
}

extension RoomGameListViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        games.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: RoomGameCell.reuseID, for: indexPath)
        if let cell = cell as? RoomGameCell, games.indices.contains(indexPath.row) {
            cell.configure(game: games[indexPath.row])
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
    }
}

private final class RoomGameCell: UITableViewCell {

    static let reuseID = "RoomGameCell"

    private let iconView = UIImageView()
    private let nameLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        iconView.contentMode = .scaleAspectFill
        iconView.clipsToBounds = true
        iconView.layer.cornerRadius = 10
        iconView.backgroundColor = Theme.Color.surfaceElevated
        iconView.image = UIImage(systemName: "gamecontroller")
        iconView.tintColor = Theme.Color.textTertiary
        iconView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(iconView)

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            iconView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 44),
            iconView.heightAnchor.constraint(equalToConstant: 44),

            nameLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            nameLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(game: RoomGameItem) {
        iconView.setImage(url: game.iconURL.flatMap(URL.init(string:)),
                          placeholder: UIImage(systemName: "gamecontroller"))
        nameLabel.text = game.name
    }
}
