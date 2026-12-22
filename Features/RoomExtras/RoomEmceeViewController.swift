import UIKit

/// 房间管理员(安卓 `AdminManagerActivity`)。
///
/// - `direct/directSeeding/emceeList` 列表
/// - `direct/directSeeding/addEmcee` 添加/移除(`isEmcee` 1/0)
/// - `direct/directSeeding/emceeDown` 全部下麦
final class RoomEmceeViewController: BaseViewController {

    private let roomId: String
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var emcees: [RoomEmcee] = []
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
        title = "管理员"
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(title: "全部下麦", style: .plain, target: self, action: #selector(downTapped)),
            UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addTapped))
        ]
        setupUI()
        load()
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "emcee")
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

    @objc private func pullToRefresh() { load() }

    private func load() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            do {
                let items = try await RoomManageService.fetchEmcees(roomId: roomId)
                await MainActor.run {
                    self.isLoading = false
                    self.emcees = items
                    self.refreshControl.endRefreshing()
                    self.tableView.reloadData()
                    self.tableView.backgroundView = items.isEmpty ? self.emptyLabel : nil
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

    @objc private func addTapped() {
        guard !isMutating else { return }
        showLoading("读取观众")
        Task {
            do {
                let viewers = try await RoomManageService.fetchViewers(roomId: roomId)
                let existing = Set(emcees.map(\.userId))
                let candidates = viewers.filter { !$0.userId.isEmpty && !existing.contains($0.userId) }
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

    private func presentPicker(_ candidates: [RoomViewer]) {
        guard !candidates.isEmpty else {
            showToast("没有可添加的观众")
            return
        }
        let alert = UIAlertController(title: "选择管理员", message: nil, preferredStyle: .actionSheet)
        for viewer in candidates {
            alert.addAction(UIAlertAction(title: viewer.nickname, style: .default) { [weak self] _ in
                self?.setEmcee(viewer.userId, isEmcee: true, name: viewer.nickname)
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

    private func setEmcee(_ userId: String, isEmcee: Bool, name: String) {
        guard !isMutating else { return }
        isMutating = true
        showLoading("处理中")
        Task {
            do {
                try await RoomManageService.setEmcee(roomId: roomId, userId: userId, isEmcee: isEmcee)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast(isEmcee ? "已设为管理员" : "已移除管理员")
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

    @objc private func downTapped() {
        guard !isMutating else { return }
        let alert = UIAlertController(title: "全部下麦",
                                      message: "确定让所有管理员下麦吗？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: .destructive) { [weak self] _ in
            guard let self, !self.isMutating else { return }
            self.isMutating = true
            self.showLoading("处理中")
            Task {
                do {
                    try await RoomManageService.emceeDown(roomId: self.roomId)
                    await MainActor.run {
                        self.isMutating = false
                        self.hideLoading()
                        self.showToast("已全部下麦")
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
        })
        present(alert, animated: true)
    }

    @objc private func removeTapped(_ sender: UIButton) {
        guard !isMutating, emcees.indices.contains(sender.tag) else { return }
        let emcee = emcees[sender.tag]
        let alert = UIAlertController(title: "移除管理员",
                                      message: "确定移除「\(emcee.nickname)」的管理员身份？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: .destructive) { [weak self] _ in
            self?.setEmcee(emcee.userId, isEmcee: false, name: emcee.nickname)
        })
        present(alert, animated: true)
    }
}

extension RoomEmceeViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        emcees.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "emcee", for: indexPath)
        guard emcees.indices.contains(indexPath.row) else { return cell }
        let emcee = emcees[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = emcee.nickname
        content.secondaryText = emcee.showId.map { "ID: \($0)" }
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
