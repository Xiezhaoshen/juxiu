import UIKit

/// 房间游戏列表(安卓 `RoomMorePop` → `trigonal/trigonalGame/list`)。
///
/// 房主 / 管理员可开始游戏、停止当前游戏、结束当前游戏,并可进入游戏麦位页。
final class RoomGameListViewController: BaseViewController {

    private let roomId: String
    private var games: [TrigonalGameItem] = []
    private var rightGames: [TrigonalGameItem] = []
    private var requestId = 0
    private var isLoading = false
    private var isMutating = false

    private let hintLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let notice = RoomExtrasNoticeView()

    init(roomId: String) {
        self.roomId = roomId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "游戏"
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "游戏麦位",
            style: .plain,
            target: self,
            action: #selector(wheatTapped)
        )
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(title: "结束", style: .plain, target: self, action: #selector(overTapped)),
            UIBarButtonItem(title: "右侧游戏", style: .plain, target: self, action: #selector(rightGamesTapped))
        ]
        setupUI()
        guard AuthManager.shared.isLoggedIn else {
            notice.show("请先登录后再查看游戏列表", retryTitle: nil)
            return
        }
        load(showSpinner: true)
    }

    private func setupUI() {
        hintLabel.text = "点击「开始」进入游戏；房主 / 管理员可结束当前游戏。"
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
        guard !isLoading else { return }
        isLoading = true
        requestId += 1
        let currentRequest = requestId
        if showSpinner { showLoading("加载游戏") }

        Task {
            async let list = RoomGameService.fetchGames(roomId: roomId)
            async let right = RoomGameService.fetchRightGames()
            do {
                let (items, rightItems) = try await (list, right)
                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.isLoading = false
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    self.games = items
                    self.rightGames = rightItems
                    self.tableView.reloadData()
                    if items.isEmpty {
                        self.notice.show("暂无可玩的开黑游戏", retryTitle: "刷新")
                    } else {
                        self.notice.hide()
                    }
                }
            } catch {
                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.isLoading = false
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    self.showError(error)
                    let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    self.notice.show("加载游戏失败：\(message)")
                }
            }
        }
    }

    @objc private func wheatTapped() {
        navigationController?.pushViewController(
            RoomGameWheatViewController(roomId: roomId),
            animated: true
        )
    }

    @objc private func overTapped() {
        guard !isMutating else { return }
        isMutating = true
        showLoading("结束游戏")
        Task {
            do {
                try await RoomGameService.overGame(roomId: roomId)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("已结束当前游戏")
                    self.load(showSpinner: false)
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

    @objc private func rightGamesTapped() {
        guard !rightGames.isEmpty else {
            showToast("暂无右侧小游戏")
            return
        }
        let alert = UIAlertController(title: "右侧小游戏", message: nil, preferredStyle: .actionSheet)
        for game in rightGames {
            alert.addAction(UIAlertAction(title: game.name, style: .default) { [weak self] _ in
                self?.start(game)
            })
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let popover = alert.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        present(alert, animated: true)
    }

    private func start(_ game: TrigonalGameItem) {
        guard !isMutating else { return }
        let gameKey = game.gameId.isEmpty ? game.id : game.gameId
        guard !gameKey.isEmpty else {
            showToast("游戏缺少 ID")
            return
        }
        isMutating = true
        showLoading("开始游戏")
        Task {
            do {
                try await RoomGameService.startGame(roomId: roomId, trigonalGameId: gameKey)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("已开始 \(game.name)")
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

extension RoomGameListViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        games.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: RoomGameCell.reuseID, for: indexPath)
        if let cell = cell as? RoomGameCell, games.indices.contains(indexPath.row) {
            let game = games[indexPath.row]
            cell.configure(game: game)
            cell.onStart = { [weak self] in self?.start(game) }
        }
        return cell
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath)
        -> UISwipeActionsConfiguration? {
        guard games.indices.contains(indexPath.row) else { return nil }
        let action = UIContextualAction(style: .destructive, title: "停止") { [weak self] _, _, completion in
            guard let self, !self.isMutating else {
                completion(false)
                return
            }
            self.isMutating = true
            self.showLoading("停止游戏")
            Task {
                do {
                    try await RoomGameService.stopGame(roomId: self.roomId)
                    await MainActor.run {
                        self.isMutating = false
                        self.hideLoading()
                        self.showToast("已停止游戏")
                        completion(true)
                    }
                } catch {
                    await MainActor.run {
                        self.isMutating = false
                        self.hideLoading()
                        self.showError(error)
                        completion(false)
                    }
                }
            }
        }
        return UISwipeActionsConfiguration(actions: [action])
    }
}

private final class RoomGameCell: UITableViewCell {

    static let reuseID = "RoomGameCell"

    private let startButton = UIButton(type: .system)
    var onStart: (() -> Void)?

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

        startButton.setTitle("开始", for: .normal)
        startButton.titleLabel?.font = Theme.Font.caption
        startButton.setTitleColor(Theme.Color.brand, for: .normal)
        startButton.layer.borderWidth = 1
        startButton.layer.borderColor = Theme.Color.brand.cgColor
        startButton.layer.cornerRadius = 14
        startButton.addTarget(self, action: #selector(startTapped), for: .touchUpInside)
        startButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(startButton)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            iconView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 44),
            iconView.heightAnchor.constraint(equalToConstant: 44),

            nameLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: startButton.leadingAnchor, constant: -8),
            nameLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),

            startButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            startButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            startButton.widthAnchor.constraint(equalToConstant: 56),
            startButton.heightAnchor.constraint(equalToConstant: 28)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func startTapped() {
        onStart?()
    }

    func configure(game: TrigonalGameItem) {
        iconView.setImage(url: game.iconURL.flatMap(URL.init(string:)),
                          placeholder: UIImage(systemName: "gamecontroller"))
        nameLabel.text = game.name
    }
}
