import UIKit

/// 我的节目单 / 歌单管理。
///
/// 对应 Android `ProgramListPop`（RoomMorePop 的节目单 / 歌单入口），
/// 后端 `RestUserOriginalController` 四个接口全部真实存在：
/// `user/userOriginal/originalList`、`addOriginal`、`editOriginal`、`deleteOriginal`。
final class RoomProgramViewController: BaseViewController {

    private var programs: [RoomProgramItem] = []
    private var currentKind: RoomProgramKind = .songList
    private var requestId = 0

    private let segmentedControl = UISegmentedControl(items: ["歌单", "节目单"])
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let notice = RoomExtrasNoticeView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "我的节目单"
        setupUI()
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "新增",
                                                            style: .plain,
                                                            target: self,
                                                            action: #selector(addTapped))
        guard AuthManager.shared.isLoggedIn else {
            notice.show("请先登录后再管理歌单", retryTitle: nil)
            return
        }
        load(showSpinner: true)
    }

    private func setupUI() {
        segmentedControl.selectedSegmentIndex = 0
        segmentedControl.selectedSegmentTintColor = Theme.Color.brand
        segmentedControl.backgroundColor = Theme.Color.surface
        segmentedControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textPrimary,
                                                 .font: Theme.Font.caption], for: .normal)
        segmentedControl.setTitleTextAttributes([.foregroundColor: UIColor.white,
                                                 .font: Theme.Font.caption], for: .selected)
        segmentedControl.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        segmentedControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmentedControl)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 60
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "program")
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
            segmentedControl.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            segmentedControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            segmentedControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            tableView.topAnchor.constraint(equalTo: segmentedControl.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            notice.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            notice.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            notice.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])
    }

    // MARK: - 加载

    @objc private func pullToRefresh() {
        load(showSpinner: false)
    }

    @objc private func segmentChanged() {
        currentKind = segmentedControl.selectedSegmentIndex == 1 ? .programList : .songList
        programs = []
        tableView.reloadData()
        guard AuthManager.shared.isLoggedIn else { return }
        load(showSpinner: true)
    }

    private func load(showSpinner: Bool) {
        guard AuthManager.shared.isLoggedIn else {
            notice.show("请先登录后再管理歌单", retryTitle: nil)
            return
        }
        requestId += 1
        let currentRequest = requestId
        if showSpinner { showLoading("加载中") }

        Task {
            do {
                let result = try await RoomExtrasService.fetchPrograms(kind: currentKind)
                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    self.programs = result.items
                    self.tableView.reloadData()
                    if self.programs.isEmpty {
                        self.notice.show(self.currentKind == .songList ? "还没有歌单" : "还没有节目单",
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
                    self.notice.show("加载失败：\(message)")
                }
            }
        }
    }

    private func reloadCurrent() {
        load(showSpinner: false)
    }

    // MARK: - 操作

    @objc private func addTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        presentEditor(item: nil)
    }

    private func presentEditor(item: RoomProgramItem?) {
        let alert = UIAlertController(title: item == nil ? "新增\(currentKind.title)" : "编辑\(currentKind.title)",
                                      message: nil,
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "名称"
            field.text = item?.name
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else {
                self.showToast("请输入名称")
                return
            }
            self.showLoading("保存")
            Task {
                do {
                    if let item {
                        try await RoomExtrasService.editProgram(id: item.id, name: name)
                    } else {
                        try await RoomExtrasService.addProgram(name: name, kind: self.currentKind)
                    }
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("保存成功")
                        self.reloadCurrent()
                    }
                } catch {
                    await MainActor.run {
                        self.hideLoading()
                        self.showError(error)
                    }
                }
            }
        })
        present(alert, animated: true)
    }

    private func confirmDelete(item: RoomProgramItem) {
        let alert = UIAlertController(title: "删除\(currentKind.title)",
                                      message: "删除「\(item.name)」？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.showLoading("删除")
            Task {
                do {
                    try await RoomExtrasService.deleteProgram(id: item.id)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("删除成功")
                        self.reloadCurrent()
                    }
                } catch {
                    await MainActor.run {
                        self.hideLoading()
                        self.showError(error)
                    }
                }
            }
        })
        present(alert, animated: true)
    }
}

// MARK: - Table

extension RoomProgramViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        programs.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "program", for: indexPath)
        guard programs.indices.contains(indexPath.row) else { return cell }
        let item = programs[indexPath.row]
        var config = cell.defaultContentConfiguration()
        config.text = item.name
        config.secondaryText = item.createTime
        config.textProperties.color = Theme.Color.textPrimary
        config.secondaryTextProperties.color = Theme.Color.textTertiary
        cell.contentConfiguration = config
        cell.backgroundColor = .clear
        return cell
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath)
        -> UISwipeActionsConfiguration? {
        guard programs.indices.contains(indexPath.row) else { return nil }
        let item = programs[indexPath.row]

        let edit = UIContextualAction(style: .normal, title: "编辑") { [weak self] _, _, completion in
            completion(false)
            self?.presentEditor(item: item)
        }
        edit.backgroundColor = Theme.Color.brand

        let delete = UIContextualAction(style: .destructive, title: "删除") { [weak self] _, _, completion in
            completion(false)
            self?.confirmDelete(item: item)
        }
        return UISwipeActionsConfiguration(actions: [edit, delete])
    }
}
