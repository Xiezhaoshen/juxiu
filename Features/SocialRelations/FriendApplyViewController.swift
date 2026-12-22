import UIKit

/// 挚友申请:我收到的 / 我发出的。
///
/// 对应 Android `user-lib/activity/FriendApplyActivity` +
/// `fragment/FriendApplyFragment`:
/// - 列表 `user/userExtend/friendApplyList`(POST,`type` + 分页)
/// - 审核 `goods/goods/bestAudit`(GET,`bestFriendId` + `status`)
/// - `status`:1 同意,2 拒绝
final class FriendApplyViewController: BaseViewController {

    private let pageSize = SocialRelationsService.defaultPageSize

    private var listType: FriendApplyListType = .received
    private var items: [FriendApplyItem] = []
    private var page = 1
    private var hasMore = true
    private var isLoading = false
    private var pendingReload = false

    private let segmented = UISegmentedControl(items: ["我收到的", "我发出的"])
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "挚友申请"
        setupUI()
        reloadFromFirstPage()
    }

    private func setupUI() {
        segmented.selectedSegmentIndex = 0
        segmented.selectedSegmentTintColor = Theme.Color.brand
        segmented.backgroundColor = Theme.Color.surface
        segmented.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        segmented.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        segmented.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        segmented.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmented)

        tableView.backgroundColor = .clear
        tableView.separatorColor = Theme.Color.separator
        tableView.separatorInset = UIEdgeInsets(top: 0, left: 72, bottom: 0, right: 0)
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 108
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(FriendApplyCell.self, forCellReuseIdentifier: FriendApplyCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "暂无申请"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            segmented.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            segmented.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            segmented.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            segmented.heightAnchor.constraint(equalToConstant: 34),

            tableView.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - 数据

    @objc private func segmentChanged() {
        listType = segmented.selectedSegmentIndex == 0 ? .received : .sent
        items = []
        page = 1
        hasMore = true
        tableView.reloadData()
        emptyLabel.isHidden = true
        reloadFromFirstPage()
    }

    @objc private func pullToRefresh() {
        reloadFromFirstPage()
    }

    private func reloadFromFirstPage(force: Bool = true) {
        if isLoading {
            pendingReload = pendingReload || force
            refreshControl.endRefreshing()
            return
        }
        isLoading = true
        Task { await fetch(page: 1, reset: true) }
    }

    private func consumePendingReloadIfNeeded() {
        guard pendingReload else { return }
        pendingReload = false
        reloadFromFirstPage()
    }

    private func loadNextPage() {
        guard !isLoading, hasMore else { return }
        isLoading = true
        Task { await fetch(page: page + 1, reset: false) }
    }

    private func fetch(page targetPage: Int, reset: Bool) async {
        let targetType = listType
        do {
            let result = try await SocialRelationsService.fetchFriendApplies(
                type: targetType,
                page: targetPage,
                pageSize: pageSize
            )
            await MainActor.run {
                self.isLoading = false
                self.refreshControl.endRefreshing()
                guard self.listType == targetType else {
                    self.consumePendingReloadIfNeeded()
                    return
                }
                if reset {
                    self.items = result.items
                } else {
                    self.items.append(contentsOf: result.items)
                }
                self.page = targetPage
                self.hasMore = result.total > self.items.count || result.items.count >= self.pageSize
                self.tableView.reloadData()
                self.emptyLabel.isHidden = !self.items.isEmpty
                self.consumePendingReloadIfNeeded()
            }
        } catch {
            await MainActor.run {
                self.isLoading = false
                self.refreshControl.endRefreshing()
                self.emptyLabel.isHidden = !self.items.isEmpty
                self.showError(error)
                self.consumePendingReloadIfNeeded()
            }
        }
    }

    // MARK: - 审核

    private func handle(item: FriendApplyItem, status: Int) {
        guard item.isPending, !item.id.isEmpty else { return }
        showLoading("处理中")
        Task {
            do {
                try await SocialRelationsService.auditFriendApply(
                    bestFriendId: item.id,
                    status: status
                )
                await MainActor.run {
                    self.hideLoading()
                    if let index = self.items.firstIndex(where: { $0.id == item.id }) {
                        self.items[index].applyStatus = status
                        self.tableView.reloadRows(at: [IndexPath(row: index, section: 0)], with: .none)
                    }
                    self.showToast(status == 1 ? "已同意" : "已拒绝")
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }
}

// MARK: - 列表

extension FriendApplyViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: FriendApplyCell.reuseID,
                                                 for: indexPath)
        guard let cell = cell as? FriendApplyCell, items.indices.contains(indexPath.row) else {
            return cell
        }
        let item = items[indexPath.row]
        cell.configure(item: item, listType: listType)
        cell.onAgree = { [weak self] in
            self?.handle(item: item, status: 1)
        }
        cell.onRefuse = { [weak self] in
            self?.handle(item: item, status: 2)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard items.indices.contains(indexPath.row) else { return }
        let item = items[indexPath.row]
        let targetId = item.counterpartId(for: listType)
        guard !targetId.isEmpty else { return }
        let controller = UserProfileViewController(userId: targetId)
        navigationController?.pushViewController(controller, animated: true)
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        if indexPath.row >= items.count - 3 {
            loadNextPage()
        }
    }
}
