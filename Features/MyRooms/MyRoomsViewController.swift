import UIKit

/// 我的房间。对应安卓 `MineRoomActivity`:
/// 自己创建的房间列表(`direct/directSeeding/directRecordList`),
/// 点直播中的房间进去,未开播提示已结束;右上角「开播」。
final class MyRoomsViewController: BaseViewController {

    private let gridLayout = UICollectionViewFlowLayout()
    private var collectionView: UICollectionView!
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var rooms: [RoomSummary] = []
    private var page = 1
    private let pageSize = 10
    private var hasMore = false
    private var isLoading = false
    private var requestId = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "我的房间"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "开播", style: .plain, target: self, action: #selector(broadcastTapped)
        )
        setupUI()
        load(reset: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard AuthManager.shared.isLoggedIn, !isLoading else { return }
        load(reset: true)
    }

    private func setupUI() {
        gridLayout.minimumInteritemSpacing = 8
        gridLayout.minimumLineSpacing = 10
        gridLayout.sectionInset = UIEdgeInsets(top: 12, left: 12, bottom: 24, right: 12)

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: gridLayout)
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(RoomCardCell.self, forCellWithReuseIdentifier: RoomCardCell.reuseID)
        collectionView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.text = "还没有房间\n点右上角「开播」创建一个"
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, multiplier: 0.8)
        ])
    }

    @objc private func broadcastTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let setup = BroadcastSetupViewController()
        setup.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(setup, animated: true)
    }

    @objc private func pullToRefresh() {
        load(reset: true)
    }

    private func load(reset: Bool) {
        guard AuthManager.shared.isLoggedIn else {
            refreshControl.endRefreshing()
            return
        }
        if !reset, (isLoading || !hasMore) { return }
        if reset {
            requestId += 1
            page = 1
            hasMore = false
        }
        let currentId = requestId
        let targetPage = reset ? 1 : page + 1
        isLoading = true
        updateEmptyState()

        Task {
            do {
                let result = try await MyRoomsService.fetchMyRooms(page: targetPage,
                                                                   pageSize: pageSize)
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    if reset {
                        self.rooms = result.items
                        self.page = 1
                    } else {
                        self.rooms.append(contentsOf: result.items)
                        self.page = targetPage
                    }
                    self.hasMore = result.items.count >= self.pageSize
                        && (result.total == 0 || self.rooms.count < result.total)
                    self.collectionView.reloadData()
                    self.updateEmptyState()
                }
            } catch {
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.updateEmptyState()
                    self.showError(error)
                }
            }
        }
    }

    private func updateEmptyState() {
        if rooms.isEmpty {
            emptyLabel.text = isLoading ? "加载中…" : "还没有房间"
            emptyLabel.isHidden = false
        } else {
            emptyLabel.isHidden = true
        }
    }
}

extension MyRoomsViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        rooms.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: RoomCardCell.reuseID,
                                                    for: indexPath)
        if let cell = cell as? RoomCardCell, rooms.indices.contains(indexPath.item) {
            cell.configure(with: rooms[indexPath.item])
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard rooms.indices.contains(indexPath.item) else { return }
        let room = rooms[indexPath.item]
        guard room.isLive else {
            showToast("房间已结束，可在开播页重新开播")
            return
        }
        let controller = RoomViewController(roomId: room.id, anchorUserId: room.anchorId)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    func collectionView(_ collectionView: UICollectionView,
                        willDisplay cell: UICollectionViewCell,
                        forItemAt indexPath: IndexPath) {
        guard hasMore, !isLoading, indexPath.item >= rooms.count - 4 else { return }
        load(reset: false)
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let inset: CGFloat = 12
        let spacing: CGFloat = 8
        let usable = collectionView.bounds.width - inset * 2 - spacing
        let width = floor(usable / 2)
        return CGSize(width: max(width, 1), height: floor(max(width, 1) * 1.12))
    }
}
