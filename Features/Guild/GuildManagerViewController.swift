import UIKit

/// 公会管理员列表。
///
/// 对应安卓 `FamilyManagerActivity`:
/// - `union/unionUser/unionManagerList` 管理员列表
/// - `union/unionUser/setManager` / `cancelManager` 设置 / 取消管理员
///
/// 成员来源复用 `union/unionUser/unionUserList`,与公会管理页成员 tab 相同。
final class GuildManagerViewController: BaseViewController {

    private let unionId: String
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var managers: [GuildManager] = []
    private var isLoading = false
    private var isMutating = false

    init(unionId: String) {
        self.unionId = unionId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "管理员"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .add,
            target: self,
            action: #selector(addTapped)
        )
        setupUI()
        load()
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "manager")
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "还没有管理员"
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

    @objc private func pullToRefresh() {
        load()
    }

    private func load() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            do {
                let items = try await GuildService.fetchManagers(unionId: unionId)
                await MainActor.run {
                    self.isLoading = false
                    self.managers = items
                    self.refreshControl.endRefreshing()
                    self.render()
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

    private func render() {
        tableView.reloadData()
        tableView.backgroundView = managers.isEmpty ? emptyLabel : nil
    }

    @objc private func addTapped() {
        guard !isMutating else { return }
        showLoading("读取成员")
        Task {
            do {
                let members = try await GuildService.fetchApplications(tab: .members,
                                                                       unionId: unionId)
                let existing = Set(managers.map(\.userId))
                let candidates = members.filter { !$0.userId.isEmpty && !existing.contains($0.userId) }
                await MainActor.run {
                    self.hideLoading()
                    self.presentPicker(candidates)
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func presentPicker(_ candidates: [GuildApplication]) {
        guard !candidates.isEmpty else {
            showToast("没有可添加的成员")
            return
        }
        let alert = UIAlertController(title: "选择管理员",
                                      message: nil,
                                      preferredStyle: .actionSheet)
        for member in candidates {
            alert.addAction(UIAlertAction(title: member.nickname, style: .default) { [weak self] _ in
                self?.setManager(member)
            })
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let popover = alert.popoverPresentationController {
            popover.sourceView = navigationItem.rightBarButtonItem?.customView ?? view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        present(alert, animated: true)
    }

    private func setManager(_ member: GuildApplication) {
        guard !isMutating else { return }
        isMutating = true
        showLoading("设置中")
        Task {
            do {
                try await GuildService.setManager(unionId: unionId, toUserId: member.userId)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("已设为管理员")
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

    @objc private func removeTapped(_ sender: UIButton) {
        guard !isMutating, managers.indices.contains(sender.tag) else { return }
        let manager = managers[sender.tag]
        let alert = UIAlertController(title: "移除管理员",
                                      message: "确定移除「\(manager.nickname)」的管理员身份？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: .destructive) { [weak self] _ in
            self?.cancelManager(manager)
        })
        present(alert, animated: true)
    }

    private func cancelManager(_ manager: GuildManager) {
        guard !isMutating else { return }
        isMutating = true
        showLoading("移除中")
        Task {
            do {
                try await GuildService.cancelManager(unionId: unionId, toUserId: manager.userId)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("已移除管理员")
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

extension GuildManagerViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        managers.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "manager", for: indexPath)
        guard managers.indices.contains(indexPath.row) else { return cell }
        let manager = managers[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = manager.nickname
        content.secondaryText = manager.showId.map { "ID: \($0)" }
        content.textProperties.font = Theme.Font.body
        content.textProperties.color = Theme.Color.textPrimary
        content.secondaryTextProperties.font = Theme.Font.caption
        content.secondaryTextProperties.color = Theme.Color.textTertiary
        cell.contentConfiguration = content
        cell.backgroundColor = .clear

        let button = UIButton(type: .system)
        button.setTitle("移除", for: .normal)
        button.titleLabel?.font = Theme.Font.footnote
        button.setTitleColor(UIColor.systemRed, for: .normal)
        button.tag = indexPath.row
        button.addTarget(self, action: #selector(removeTapped(_:)), for: .touchUpInside)
        cell.accessoryView = button
        return cell
    }
}
