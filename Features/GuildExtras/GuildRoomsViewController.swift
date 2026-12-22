import UIKit

/// 公会房间。对应安卓 `FamilyRoomListActivity`(派对房间)。
final class GuildRoomsViewController: BaseViewController {

    private let unionId: String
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

    init(unionId: String) {
        self.unionId = unionId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "公会房间"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "房间流水",
            style: .plain,
            target: self,
            action: #selector(roomBillsTapped)
        )
        setupUI()
        load(reset: true)
    }

    @objc private func roomBillsTapped() {
        guard !rooms.isEmpty else {
            showToast("当前没有公会房间")
            return
        }
        let alert = UIAlertController(title: "选择房间查看流水", message: nil, preferredStyle: .actionSheet)
        for room in rooms {
            alert.addAction(UIAlertAction(title: room.title, style: .default) { [weak self] _ in
                let controller = GuildRoomBillViewController(roomId: room.id)
                self?.navigationController?.pushViewController(controller, animated: true)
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

    private func setupUI() {
        gridLayout.minimumInteritemSpacing = 8
        gridLayout.minimumLineSpacing = 10
        gridLayout.sectionInset = UIEdgeInsets(top: 8, left: 12, bottom: 24, right: 12)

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
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    @objc private func pullToRefresh() {
        load(reset: true)
    }

    private func load(reset: Bool) {
        if !reset, (isLoading || !hasMore) { return }
        if reset {
            requestId += 1
            page = 1
            rooms = []
            hasMore = false
            collectionView.reloadData()
        }
        let currentId = requestId
        let targetPage = reset ? 1 : page + 1
        isLoading = true
        updateEmptyState()

        Task {
            do {
                let result = try await GuildExtrasService.fetchRooms(unionId: unionId,
                                                                     page: targetPage,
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
            emptyLabel.text = isLoading ? "加载中…" : "公会还没有房间"
            emptyLabel.isHidden = false
        } else {
            emptyLabel.isHidden = true
        }
    }
}

extension GuildRoomsViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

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
        collectionView.deselectItem(at: indexPath, animated: true)
        guard rooms.indices.contains(indexPath.item) else { return }
        let room = rooms[indexPath.item]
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
