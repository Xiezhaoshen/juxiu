import UIKit

/// 更换房型 / 转房型页。
///
/// 对应 Android `ChangeRoomActivity` 与 `RoomMorePop` 的「转换房间类型」
/// 「转 KTV / 转双人房」。后端真实接口：
/// - 类型列表 `direct/directSeedingType/businessTypelist`（GET）
/// - 更换类型 `direct/directSeedingType/updateSeedingType`（GET）
/// - 快捷转换 `toDuet` / `toKtv` / `toPat` / `toRegular` / `toMarry`（GET）
///
/// Android 里旧的 `live/directSeeding/updateType` 在本套后端 **不存在**，
/// 所以这里没有使用它。
final class RoomChangeTypeViewController: BaseViewController {

    private let roomId: String
    private let isHost: Bool

    private var types: [RoomTypeOption] = []
    private var requestId = 0

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let notice = RoomExtrasNoticeView()

    private let quickActions: [(title: String, note: String)] = [
        ("转双人房", "仅 4 号 PK 房可转，且麦上最多两人"),
        ("转多人 KTV 房", "仅双人房可转，返回多人麦位"),
        ("转拍卖房", "仅营业厅可转"),
        ("转回普通房", "清除结婚 / 拍卖状态并重置麦位"),
        ("转结婚房", "仅相亲厅可转，需要两位用户")
    ]

    init(roomId: String, isHost: Bool) {
        self.roomId = roomId
        self.isHost = isHost
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "更换房型"
        setupUI()

        guard AuthManager.shared.isLoggedIn else {
            notice.show("请先登录后再更换房型", retryTitle: nil)
            return
        }
        guard isHost else {
            notice.show("仅主播可以更换房型", retryTitle: nil)
            return
        }
        load(showSpinner: true)
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "roomType")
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
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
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
        guard AuthManager.shared.isLoggedIn, isHost else { return }
        requestId += 1
        let currentRequest = requestId
        if showSpinner { showLoading("加载房型") }

        Task {
            do {
                let items = try await RoomExtrasService.fetchRoomTypes()
                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    self.types = items
                    self.notice.hide()
                    self.tableView.reloadData()
                }
            } catch {
                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    self.showError(error)
                    let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    self.notice.show("加载房型失败：\(message)")
                }
            }
        }
    }

    // MARK: - 更换房型

    private func confirmChangeType(_ type: RoomTypeOption) {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        if type.roomType == 3 {
            loadTagsThenPick(for: type)
        } else {
            presentUpdateConfirm(type: type, tagId: "")
        }
    }

    private func loadTagsThenPick(for type: RoomTypeOption) {
        showLoading("加载标签")
        Task {
            do {
                let tags = try await RoomExtrasService.fetchRoomTags()
                await MainActor.run {
                    self.hideLoading()
                    guard !tags.isEmpty else {
                        self.showToast("当前没有可用标签")
                        return
                    }
                    self.presentTagPicker(tags: tags, for: type)
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func presentTagPicker(tags: [RoomTagOption], for type: RoomTypeOption) {
        let sheet = UIAlertController(title: "选择标签", message: type.title, preferredStyle: .actionSheet)
        for tag in tags where !tag.id.isEmpty {
            sheet.addAction(UIAlertAction(title: tag.title, style: .default) { [weak self] _ in
                self?.presentUpdateConfirm(type: type, tagId: tag.id)
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        configurePopover(for: sheet)
        present(sheet, animated: true)
    }

    private func presentUpdateConfirm(type: RoomTypeOption, tagId: String) {
        let alert = UIAlertController(title: "更换房型",
                                      message: "将当前房间更换为「\(type.title)」？\n更换后麦位会被重置。",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确认更换", style: .default) { [weak self] _ in
            guard let self else { return }
            self.showLoading("更换房型")
            Task {
                do {
                    try await RoomExtrasService.updateRoomType(roomId: self.roomId,
                                                               typeId: type.id,
                                                               tagId: tagId)
                    await MainActor.run {
                        self.hideLoading()
                        self.finishSuccess("更换成功")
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

    // MARK: - 快捷转房

    private func confirmQuickAction(at index: Int) {
        guard quickActions.indices.contains(index) else { return }
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let action = quickActions[index]
        let alert = UIAlertController(title: action.title,
                                      message: "\(action.note)。\n确认执行？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: .default) { [weak self] _ in
            guard let self else { return }
            self.showLoading(action.title)
            Task {
                do {
                    try await self.performQuickAction(index: index)
                    await MainActor.run {
                        self.hideLoading()
                        self.finishSuccess("\(action.title)成功")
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

    private func performQuickAction(index: Int) async throws {
        switch index {
        case 0:
            try await RoomExtrasService.toDuet(roomId: roomId)
        case 1:
            try await RoomExtrasService.toKTV(roomId: roomId)
        case 2:
            try await RoomExtrasService.toAuctionRoom(roomId: roomId)
        case 3:
            try await RoomExtrasService.toRegularRoom(roomId: roomId)
        default:
            // 转结婚房需要两个用户，单独走 promptMarry。
            break
        }
    }

    private func promptMarry() {
        let alert = UIAlertController(title: "转结婚房",
                                      message: "输入要带入结婚房的两位用户 ID（仅相亲厅可转）",
                                      preferredStyle: .alert)
        alert.addTextField { field in field.placeholder = "用户 ID 1" }
        alert.addTextField { field in field.placeholder = "用户 ID 2" }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确认", style: .default) { [weak self, weak alert] _ in
            let first = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let secondField = alert?.textFields?[1]
            let second = secondField?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !first.isEmpty, !second.isEmpty else {
                self?.showToast("请填写两位用户 ID")
                return
            }
            guard first != second else {
                self?.showToast("两位用户不能相同")
                return
            }
            guard let self else { return }
            self.showLoading("转结婚房")
            Task {
                do {
                    try await RoomExtrasService.toMarryRoom(roomId: self.roomId,
                                                            toUserIds: "\(first),\(second)")
                    await MainActor.run {
                        self.hideLoading()
                        self.finishSuccess("转结婚房成功")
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

    private func configurePopover(for sheet: UIAlertController) {
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
    }

    private func finishSuccess(_ message: String) {
        showToast(message)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.navigationController?.popViewController(animated: true)
        }
    }
}

// MARK: - Table

extension RoomChangeTypeViewController: UITableViewDataSource, UITableViewDelegate {

    func numberOfSections(in tableView: UITableView) -> Int {
        2
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if section == 0 {
            return types.count
        }
        return quickActions.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        if section == 0 {
            return "房间类型（营业厅）"
        }
        return "快捷转房"
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 1 {
            return "快捷转房由后端按当前房型与麦位状态校验，不满足条件时会直接返回错误原因。"
        }
        return nil
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "roomType", for: indexPath)
        cell.backgroundColor = .clear
        var config = cell.defaultContentConfiguration()

        if indexPath.section == 0 {
            guard types.indices.contains(indexPath.row) else { return cell }
            let type = types[indexPath.row]
            config.text = type.title
            config.secondaryText = "\(type.roomTypeText) · \(type.wheatNum) 个麦位"
        } else {
            guard quickActions.indices.contains(indexPath.row) else { return cell }
            config.text = quickActions[indexPath.row].title
            config.secondaryText = quickActions[indexPath.row].note
        }
        config.textProperties.color = Theme.Color.textPrimary
        config.secondaryTextProperties.color = Theme.Color.textTertiary
        cell.contentConfiguration = config
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 {
            guard types.indices.contains(indexPath.row) else { return }
            confirmChangeType(types[indexPath.row])
        } else {
            guard quickActions.indices.contains(indexPath.row) else { return }
            if indexPath.row == 4 {
                promptMarry()
            } else {
                confirmQuickAction(at: indexPath.row)
            }
        }
    }
}
