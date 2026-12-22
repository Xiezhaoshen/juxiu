import UIKit

/// PK 管理 / 邀请页。
///
/// 接口来自线上 `direct/directPkRecord/*` 与 `direct/directPkCause/list`。
/// 当前 PK 记录复用 `PKScoreboard.make` 展示;候选房间可邀请或直接开始。
final class RoomPKViewController: BaseViewController {

    private let roomId: String
    private let statusLabel = UILabel()
    private let endButton = UIButton(type: .system)
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var current: JSONObject?
    private var rooms: [PKRoomSummary] = []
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
        title = "PK"
        setupUI()
        load()
    }

    private func setupUI() {
        statusLabel.font = Theme.Font.footnote
        statusLabel.textColor = Theme.Color.textSecondary
        statusLabel.numberOfLines = 0
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusLabel)

        endButton.setTitle("提前结束 PK", for: .normal)
        endButton.titleLabel?.font = Theme.Font.footnote
        endButton.setTitleColor(Theme.Color.brand, for: .normal)
        endButton.addTarget(self, action: #selector(endTapped), for: .touchUpInside)
        endButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(endButton)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 68
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "pkroom")
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "暂无可邀请的房间"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center

        NSLayoutConstraint.activate([
            statusLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: endButton.leadingAnchor, constant: -8),

            endButton.centerYAnchor.constraint(equalTo: statusLabel.centerYAnchor),
            endButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            tableView.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 8),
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
                let current = try await RoomPKService.fetchCurrent(roomId: roomId)
                let rooms = try await RoomPKService.fetchRooms(roomId: roomId)
                await MainActor.run {
                    self.isLoading = false
                    self.current = current
                    self.rooms = rooms
                    self.refreshControl.endRefreshing()
                    self.renderCurrent()
                    self.tableView.reloadData()
                    self.tableView.backgroundView = rooms.isEmpty ? self.emptyLabel : nil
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

    private func renderCurrent() {
        guard let current, let board = PKScoreboard.make(from: current) else {
            statusLabel.text = current == nil ? "当前没有进行中的 PK" : "PK 进行中"
            endButton.isHidden = current == nil
            return
        }
        statusLabel.text = "\(board.left.nickname) \(Int(board.left.score)) : \(Int(board.right.score)) \(board.right.nickname)  剩余 \(board.countdownText)"
        endButton.isHidden = false
    }

    @objc private func endTapped() {
        guard let current, !isMutating else { return }
        let pkId = current.string("pkId", "id") ?? ""
        guard !pkId.isEmpty else {
            showToast("当前 PK 缺少 pkId")
            return
        }
        showLoading("读取原因")
        Task {
            do {
                let causes = try await RoomPKService.fetchCauses()
                await MainActor.run {
                    self.hideLoading()
                    self.chooseCause(causes, pkId: pkId)
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func chooseCause(_ causes: [PKCause], pkId: String) {
        let alert = UIAlertController(title: "提前结束 PK", message: "请选择结束原因", preferredStyle: .actionSheet)
        for cause in causes {
            alert.addAction(UIAlertAction(title: cause.name, style: .destructive) { [weak self] _ in
                self?.finish(pkId: pkId, causeId: cause.id)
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

    private func finish(pkId: String, causeId: String) {
        guard !isMutating else { return }
        isMutating = true
        showLoading("结束中")
        Task {
            do {
                try await RoomPKService.finish(pkId: pkId, endCause: causeId)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("PK 已结束")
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

    private func invite(_ room: PKRoomSummary) {
        guard !isMutating else { return }
        isMutating = true
        showLoading("邀请中")
        Task {
            do {
                try await RoomPKService.invite(roomId: roomId, invitedRoomId: room.id)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("已发送 PK 邀请，等待对方同意")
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

    private func start(_ room: PKRoomSummary) {
        guard !isMutating else { return }
        guard let selfUserId = TokenStore.shared.userId, !selfUserId.isEmpty else {
            showToast("请先登录")
            return
        }
        guard !room.userId.isEmpty else {
            showToast("对方房间缺少主播 ID")
            return
        }
        isMutating = true
        showLoading("开始 PK")
        Task {
            do {
                try await RoomPKService.start(roomId: roomId,
                                              opponentRoomId: room.id,
                                              selfUserId: selfUserId,
                                              opponentUserId: room.userId)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("PK 已开始")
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

    @objc private func inviteTapped(_ sender: UIButton) {
        guard rooms.indices.contains(sender.tag) else { return }
        invite(rooms[sender.tag])
    }

    @objc private func startTapped(_ sender: UIButton) {
        guard rooms.indices.contains(sender.tag) else { return }
        start(rooms[sender.tag])
    }
}

extension RoomPKViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rooms.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "pkroom", for: indexPath)
        guard rooms.indices.contains(indexPath.row) else { return cell }
        let room = rooms[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = room.title
        content.secondaryText = room.nickname
        content.textProperties.font = Theme.Font.body
        content.textProperties.color = Theme.Color.textPrimary
        content.secondaryTextProperties.font = Theme.Font.caption
        content.secondaryTextProperties.color = Theme.Color.textTertiary
        cell.contentConfiguration = content
        cell.backgroundColor = .clear

        let inviteButton = UIButton(type: .system)
        inviteButton.setTitle("邀请", for: .normal)
        inviteButton.titleLabel?.font = Theme.Font.caption
        inviteButton.setTitleColor(Theme.Color.brand, for: .normal)
        inviteButton.tag = indexPath.row
        inviteButton.addTarget(self, action: #selector(inviteTapped(_:)), for: .touchUpInside)

        let startButton = UIButton(type: .system)
        startButton.setTitle("开始", for: .normal)
        startButton.titleLabel?.font = Theme.Font.caption
        startButton.setTitleColor(Theme.Color.textPrimary, for: .normal)
        startButton.tag = indexPath.row
        startButton.addTarget(self, action: #selector(startTapped(_:)), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [inviteButton, startButton])
        stack.axis = .horizontal
        stack.spacing = 8
        cell.accessoryView = stack
        return cell
    }
}
