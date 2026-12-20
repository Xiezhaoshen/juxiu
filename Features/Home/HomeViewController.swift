import UIKit

/// 首页:直播房间列表。
///
/// P0 目标:验证 `direct/directSeeding/chatList` 能通、能渲染、能点进直播间。
/// 列表预览播放器(Android 的 `TXLivePlayer` 静音预览)放到 P1,
/// 因为 iOS 侧需要「播放器实例池 + 可见性驱动」,不能像 Android 那样每个 cell 都 new 一个。
final class HomeViewController: BaseViewController {

    private let viewModel = HomeViewModel()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "首页"
        setupUI()
        bind()
        Task { await viewModel.reload() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !AuthManager.shared.isLoggedIn {
            navigationItem.rightBarButtonItem = UIBarButtonItem(
                title: "登录", style: .plain, target: self, action: #selector(loginTapped)
            )
        } else {
            navigationItem.rightBarButtonItem = nil
        }
    }

    // MARK: - UI

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 96
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(RoomSummaryCell.self, forCellReuseIdentifier: RoomSummaryCell.reuseID)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        view.addSubview(tableView)

        emptyLabel.text = "还没有直播,稍后再来看看"
        emptyLabel.font = Theme.Font.body
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private func bind() {
        viewModel.onChange = { [weak self] state in
            guard let self else { return }
            switch state {
            case .idle:
                break
            case .loading:
                self.emptyLabel.isHidden = true
            case .loaded:
                self.tableView.reloadData()
                self.emptyLabel.isHidden = !self.viewModel.rooms.isEmpty
            case let .failed(message):
                self.showToast(message)
                self.emptyLabel.isHidden = !self.viewModel.rooms.isEmpty
            }
            self.refreshControl.endRefreshing()
        }
    }

    // MARK: - Actions

    @objc private func pullToRefresh() {
        Task { await viewModel.reload() }
    }

    @objc private func loginTapped() {
        let login = UINavigationController(rootViewController: LoginViewController())
        login.modalPresentationStyle = .fullScreen
        present(login, animated: true)
    }
}

// MARK: - UITableViewDataSource

extension HomeViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        viewModel.rooms.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: RoomSummaryCell.reuseID, for: indexPath)
        if let cell = cell as? RoomSummaryCell {
            cell.configure(with: viewModel.rooms[indexPath.row])
        }
        return cell
    }
}

// MARK: - UITableViewDelegate

extension HomeViewController: UITableViewDelegate {

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let room = viewModel.rooms[indexPath.row]
        let controller = RoomViewController(roomId: room.id, anchorUserId: room.anchorId)
        controller.hidesBottomBarWhenPushed = true
        // 注入列表上下文,支持上下滑切房
        controller.swipeContext = (rooms: viewModel.rooms, index: indexPath.row)
        navigationController?.pushViewController(controller, animated: true)
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        guard indexPath.row >= viewModel.rooms.count - 3 else { return }
        Task { await viewModel.loadMore() }
    }
}
