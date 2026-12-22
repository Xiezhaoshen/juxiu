import UIKit

/// 搜索页。对应安卓 `SearchActivity`:
/// 两个 tab(房间 / 用户),输入关键字后分别调
/// `direct/directSeeding/chatList` 与 `user/userList`。
final class SearchViewController: BaseViewController {

    private let searchBar = UISearchBar()
    private let segment = UISegmentedControl(items: ["房间", "用户"])
    private let gridLayout = UICollectionViewFlowLayout()
    private var collectionView: UICollectionView!
    private let userTableView = UITableView(frame: .zero, style: .plain)
    private let emptyLabel = UILabel()

    private var rooms: [RoomSummary] = []
    private var users: [SearchUser] = []
    private var activeTab = 0
    private let pageSize = 10
    private var keyword = ""
    private var roomPage = 1
    private var userPage = 1
    private var roomHasMore = false
    private var userHasMore = false
    private var isLoadingRooms = false
    private var isLoadingUsers = false
    private var roomRequestId = 0
    private var userRequestId = 0
    private var loadedRoomKeyword: String?
    private var loadedUserKeyword: String?
    private var searchWorkItem: DispatchWorkItem?
    private var pendingFollowIds: Set<String> = []

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "搜索"
        setupUI()
        loadRooms(reset: true)
    }

    // MARK: - UI

    private func setupUI() {
        searchBar.placeholder = "搜索房间号 / 用户"
        searchBar.delegate = self
        searchBar.backgroundImage = UIImage()
        searchBar.isTranslucent = false
        searchBar.barTintColor = .clear
        searchBar.showsCancelButton = false
        searchBar.searchTextField.backgroundColor = Theme.Color.surface
        searchBar.searchTextField.textColor = .white
        searchBar.searchTextField.autocapitalizationType = .none
        searchBar.searchTextField.attributedPlaceholder = NSAttributedString(
            string: "搜索房间号 / 用户",
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
        searchBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(searchBar)

        segment.selectedSegmentIndex = 0
        segment.selectedSegmentTintColor = Theme.Color.brand
        segment.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        segment.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        segment.addTarget(self, action: #selector(tabChanged), for: .valueChanged)
        segment.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segment)

        gridLayout.minimumInteritemSpacing = 8
        gridLayout.minimumLineSpacing = 10
        gridLayout.sectionInset = UIEdgeInsets(top: 4, left: 12, bottom: 24, right: 12)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: gridLayout)
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.keyboardDismissMode = .onDrag
        collectionView.register(RoomCardCell.self, forCellWithReuseIdentifier: RoomCardCell.reuseID)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        userTableView.backgroundColor = .clear
        userTableView.separatorStyle = .none
        userTableView.rowHeight = 80
        userTableView.dataSource = self
        userTableView.delegate = self
        userTableView.keyboardDismissMode = .onDrag
        userTableView.register(SearchUserCell.self, forCellReuseIdentifier: SearchUserCell.reuseID)
        userTableView.isHidden = true
        userTableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(userTableView)

        emptyLabel.font = Theme.Font.body
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            searchBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            searchBar.heightAnchor.constraint(equalToConstant: 44),

            segment.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 4),
            segment.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            segment.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            segment.heightAnchor.constraint(equalToConstant: 32),

            collectionView.topAnchor.constraint(equalTo: segment.bottomAnchor, constant: 8),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            userTableView.topAnchor.constraint(equalTo: segment.bottomAnchor, constant: 8),
            userTableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            userTableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            userTableView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, multiplier: 0.8)
        ])
    }

    // MARK: - 搜索

    @objc private func tabChanged() {
        activeTab = segment.selectedSegmentIndex
        collectionView.isHidden = activeTab != 0
        userTableView.isHidden = activeTab != 1
        updateEmptyState()

        if activeTab == 0, !isLoadingRooms, loadedRoomKeyword != keyword {
            loadRooms(reset: true)
        } else if activeTab == 1, !isLoadingUsers, loadedUserKeyword != keyword {
            loadUsers(reset: true)
        }
    }

    private func beginSearch() {
        keyword = (searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if activeTab == 0 {
            loadRooms(reset: true)
        } else {
            loadUsers(reset: true)
        }
    }

    private func loadRooms(reset: Bool) {
        if !reset, (isLoadingRooms || !roomHasMore) { return }
        let query = keyword
        if reset {
            roomRequestId += 1
            roomPage = 1
            rooms = []
            roomHasMore = false
            loadedRoomKeyword = nil
            collectionView.reloadData()
        }
        let requestId = roomRequestId
        let targetPage = reset ? 1 : roomPage + 1
        isLoadingRooms = true
        if reset { updateEmptyState() }

        Task {
            do {
                let result = try await SearchService.searchRooms(keyword: query,
                                                                 page: targetPage,
                                                                 pageSize: pageSize)
                await MainActor.run {
                    guard requestId == self.roomRequestId else { return }
                    self.isLoadingRooms = false
                    self.loadedRoomKeyword = query
                    if reset {
                        self.rooms = result.items
                        self.roomPage = 1
                    } else {
                        self.rooms.append(contentsOf: result.items)
                        self.roomPage = targetPage
                    }
                    self.roomHasMore = result.items.count >= self.pageSize
                    self.collectionView.reloadData()
                    self.updateEmptyState()
                }
            } catch {
                await MainActor.run {
                    guard requestId == self.roomRequestId else { return }
                    self.isLoadingRooms = false
                    if reset {
                        self.rooms = []
                        self.loadedRoomKeyword = nil
                        self.collectionView.reloadData()
                    }
                    self.roomHasMore = false
                    self.updateEmptyState()
                    self.showError(error)
                }
            }
        }
    }

    private func loadUsers(reset: Bool) {
        if !reset, (isLoadingUsers || !userHasMore) { return }
        if !AuthManager.shared.isLoggedIn {
            users = []
            loadedUserKeyword = keyword
            userHasMore = false
            userTableView.reloadData()
            updateEmptyState()
            return
        }

        let query = keyword
        if reset {
            userRequestId += 1
            userPage = 1
            users = []
            userHasMore = false
            loadedUserKeyword = nil
            userTableView.reloadData()
        }
        let requestId = userRequestId
        let targetPage = reset ? 1 : userPage + 1
        isLoadingUsers = true
        if reset { updateEmptyState() }

        Task {
            do {
                let result = try await SearchService.searchUsers(keyword: query,
                                                                 page: targetPage,
                                                                 pageSize: pageSize)
                await MainActor.run {
                    guard requestId == self.userRequestId else { return }
                    self.isLoadingUsers = false
                    self.loadedUserKeyword = query
                    if reset {
                        self.users = result.items
                        self.userPage = 1
                    } else {
                        self.users.append(contentsOf: result.items)
                        self.userPage = targetPage
                    }
                    self.userHasMore = result.items.count >= self.pageSize
                    self.userTableView.reloadData()
                    self.updateEmptyState()
                }
            } catch {
                await MainActor.run {
                    guard requestId == self.userRequestId else { return }
                    self.isLoadingUsers = false
                    if reset {
                        self.users = []
                        self.loadedUserKeyword = nil
                        self.userTableView.reloadData()
                    }
                    self.userHasMore = false
                    self.updateEmptyState()
                    self.showError(error)
                }
            }
        }
    }

    private func updateEmptyState() {
        if activeTab == 0 {
            if !rooms.isEmpty {
                emptyLabel.isHidden = true
                return
            }
            emptyLabel.text = isLoadingRooms ? "搜索中…" : "没有找到相关房间"
        } else {
            if !AuthManager.shared.isLoggedIn {
                emptyLabel.text = "登录后搜索用户"
                emptyLabel.isHidden = false
                return
            }
            if !users.isEmpty {
                emptyLabel.isHidden = true
                return
            }
            emptyLabel.text = isLoadingUsers ? "搜索中…" : "没有找到相关用户"
        }
        emptyLabel.isHidden = false
    }

    // MARK: - 交互

    private func showUserCard(_ user: SearchUser) {
        let card = UserCardView(userId: user.id, nickname: user.nickname, avatar: user.avatar)
        card.onAction = { [weak self] action in
            switch action {
            case "message":
                self?.showToast("私信入口在另一分支接入")
            case "profile":
                let controller = UserProfileViewController(userId: user.id)
                self?.navigationController?.pushViewController(controller, animated: true)
            case "gift":
                self?.showToast("进入 TA 的直播间再送礼")
            default:
                break
            }
        }
        card.onFollowChanged = { [weak self] following in
            self?.setFollowing(userId: user.id, following: following)
        }
        card.present(in: view)
    }

    private func toggleFollow(userId: String) {
        guard let index = users.firstIndex(where: { $0.id == userId }),
              !pendingFollowIds.contains(userId) else {
            return
        }
        let user = users[index]
        let currentlyFollowing = user.isFollowing == true
        pendingFollowIds.insert(userId)

        Task {
            do {
                let result = try await SocialService.toggleFollow(
                    userId: userId,
                    currentlyFollowing: currentlyFollowing
                )
                await MainActor.run {
                    self.pendingFollowIds.remove(userId)
                    self.setFollowing(userId: userId, following: result)
                }
            } catch {
                await MainActor.run {
                    self.pendingFollowIds.remove(userId)
                    self.showError(error)
                }
            }
        }
    }

    private func setFollowing(userId: String, following: Bool) {
        guard let index = users.firstIndex(where: { $0.id == userId }) else { return }
        users[index].setFollowing(following)
        let indexPath = IndexPath(row: index, section: 0)
        if userTableView.indexPathsForVisibleRows?.contains(indexPath) == true {
            userTableView.reloadRows(at: [indexPath], with: .none)
        }
    }
}

// MARK: - 搜索栏

extension SearchViewController: UISearchBarDelegate {

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        searchWorkItem?.cancel()
        keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = DispatchWorkItem { [weak self] in
            self?.beginSearch()
        }
        searchWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchWorkItem?.cancel()
        searchBar.resignFirstResponder()
        beginSearch()
    }
}

// MARK: - 房间结果

extension SearchViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        rooms.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: RoomCardCell.reuseID,
            for: indexPath
        )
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
        guard activeTab == 0,
              roomHasMore,
              !isLoadingRooms,
              indexPath.item >= rooms.count - 4 else { return }
        loadRooms(reset: false)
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

// MARK: - 用户结果

extension SearchViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        users.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: SearchUserCell.reuseID,
                                                for: indexPath)
        guard let cell = cell as? SearchUserCell, users.indices.contains(indexPath.row) else {
            return cell
        }
        let user = users[indexPath.row]
        cell.configure(with: user)
        cell.onFollow = { [weak self] in
            self?.toggleFollow(userId: user.id)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard users.indices.contains(indexPath.row) else { return }
        showUserCard(users[indexPath.row])
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        guard activeTab == 1,
              userHasMore,
              !isLoadingUsers,
              indexPath.row >= users.count - 4 else { return }
        loadUsers(reset: false)
    }
}
