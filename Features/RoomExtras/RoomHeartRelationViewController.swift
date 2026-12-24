import UIKit

/// 牵手 / 良缘关系列表。
///
/// Android `PlanetRelationListActivity` 的入口文案是「牵手关系」，它实际调用的
/// 接口是 `direct/directHeartRate/getPage`（`DirectHeartRateVO`），不是 planet /
/// guardian 命名接口。后端确实没有星球 / 守护专用接口；这里实现的是这条真实链路。
final class RoomHeartRelationViewController: BaseViewController {

    private var relations: [RoomHeartRelation] = []
    private var keyword = ""
    private var requestId = 0

    private let searchBar = UISearchBar()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let notice = RoomExtrasNoticeView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "牵手 / 良缘关系"
        setupUI()
        guard AuthManager.shared.isLoggedIn else {
            notice.show("请先登录后再查看关系", retryTitle: nil)
            return
        }
        load(showSpinner: true)
    }

    private func setupUI() {
        searchBar.placeholder = "搜索昵称 / 关系"
        searchBar.searchBarStyle = .minimal
        searchBar.delegate = self
        searchBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(searchBar)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 72
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(RoomHeartRelationCell.self,
                           forCellReuseIdentifier: RoomHeartRelationCell.reuseID)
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
            searchBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),

            tableView.topAnchor.constraint(equalTo: searchBar.bottomAnchor),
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
            notice.show("请先登录后再查看关系", retryTitle: nil)
            return
        }
        requestId += 1
        let currentRequest = requestId
        if showSpinner { showLoading("加载关系") }

        Task {
            do {
                let result = try await RoomExtrasService.fetchHeartRelations(keyword: keyword)
                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    self.relations = result.items
                    self.tableView.reloadData()
                    if self.relations.isEmpty {
                        self.notice.show(self.keyword.isEmpty ? "暂无牵手 / 良缘记录" : "没有匹配的关系",
                                         retryTitle: "刷新")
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
                    self.notice.show("加载关系失败：\(message)")
                }
            }
        }
    }
}

// MARK: - Search

extension RoomHeartRelationViewController: UISearchBarDelegate {

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        keyword = searchBar.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        searchBar.resignFirstResponder()
        load(showSpinner: true)
    }

    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        searchBar.text = ""
        keyword = ""
        searchBar.resignFirstResponder()
        load(showSpinner: false)
    }
}

// MARK: - Table

extension RoomHeartRelationViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        relations.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: RoomHeartRelationCell.reuseID,
                                                 for: indexPath)
        if let cell = cell as? RoomHeartRelationCell, relations.indices.contains(indexPath.row) {
            cell.configure(relation: relations[indexPath.row])
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard relations.indices.contains(indexPath.row) else { return }
        let relation = relations[indexPath.row]
        guard !relation.userId.isEmpty else { return }
        let controller = UserProfileViewController(userId: relation.userId)
        navigationController?.pushViewController(controller, animated: true)
    }

    /// 左滑删除良缘关系(线上 `deleteHeartRate`)。
    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath)
        -> UISwipeActionsConfiguration? {
        guard relations.indices.contains(indexPath.row) else { return nil }
        let relation = relations[indexPath.row]
        let goodFateId = relation.goodFateId.isEmpty ? relation.id : relation.goodFateId
        guard !goodFateId.isEmpty else { return nil }
        let action = UIContextualAction(style: .destructive, title: "解除") { [weak self] _, _, done in
            guard let self else { done(false); return }
            self.confirmDelete(relation, goodFateId: goodFateId) { done($0) }
        }
        return UISwipeActionsConfiguration(actions: [action])
    }

    private func confirmDelete(_ relation: RoomHeartRelation,
                               goodFateId: String,
                               completion: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: "解除良缘关系",
                                      message: "确定解除与「\(relation.toUserName)」的良缘关系吗？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completion(false) })
        alert.addAction(UIAlertAction(title: "解除", style: .destructive) { [weak self] _ in
            guard let self else { completion(false); return }
            self.showLoading("处理中")
            Task {
                do {
                    try await RoomExtrasService.deleteHeartRelation(goodFateId: goodFateId)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("已解除")
                        self.load(showSpinner: false)
                        completion(true)
                    }
                } catch {
                    await MainActor.run {
                        self.hideLoading()
                        self.showError(error)
                        completion(false)
                    }
                }
            }
        })
        present(alert, animated: true)
    }
}

// MARK: - 单元格

private final class RoomHeartRelationCell: UITableViewCell {

    static let reuseID = "RoomHeartRelationCell"

    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let dateLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        subtitleLabel.font = Theme.Font.caption
        subtitleLabel.textColor = Theme.Color.textTertiary
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(subtitleLabel)

        dateLabel.font = Theme.Font.caption
        dateLabel.textColor = Theme.Color.textTertiary
        dateLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(dateLabel)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: dateLabel.leadingAnchor, constant: -8),

            dateLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            dateLabel.centerYAnchor.constraint(equalTo: subtitleLabel.centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(relation: RoomHeartRelation) {
        titleLabel.text = relation.title
        subtitleLabel.text = relation.subtitle
        dateLabel.text = relation.expirationDate.isEmpty ? relation.createTime : relation.expirationDate
    }
}
