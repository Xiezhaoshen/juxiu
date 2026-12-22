import UIKit

/// KTV 点歌 / 切歌页。
///
/// 对应 Android `KSongSettingPop` 中的「在线歌单」「已点歌单」两个页签，
/// 后端接口来自 `RestDirectOriginalController`：
/// - 歌单：`directOriginal/originalList`
/// - 已点：`directOriginal/originalPlayList`
/// - 点歌：`directOriginal/clickOriginal`
/// - 开始 / 结束演唱：`startSing` / `stopSing`
/// - 歌曲管理（仅房主 / 管理员）：`addOriginal` / `editOriginal` / `deleteOriginal`
///
/// 后端 `RestDirectUserOriginalController.chooseSong` 也存在，但那是另一套
/// 「点唱厅」歌单体系（需先配置礼物单价）；当前 Android 的 KTV 入口没有调用它，
/// 因此这里按 Android 实际使用的 `directOriginal` 实现，避免造出两套互不兼容的入口。
final class RoomKTVViewController: BaseViewController {

    private let roomId: String
    private let canManageSongs: Bool

    private var songs: [RoomKTVSong] = []
    private var orders: [RoomKTVOrder] = []
    private var requestId = 0

    private let nowLabel = UILabel()
    private let hintLabel = UILabel()
    private let segmentedControl = UISegmentedControl(items: ["在线歌单", "已点歌单"])
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let notice = RoomExtrasNoticeView()

    init(roomId: String, canManageSongs: Bool) {
        self.roomId = roomId
        self.canManageSongs = canManageSongs
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        RoomKTVSync.shared.onChange = nil
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "KTV 点歌"
        setupUI()
        // 其他端点歌 / 开始演唱 / 结束演唱时,服务端会往房间群发
        // start_sing / stop_sing;收到后刷新已点列表与"正在唱"。
        RoomKTVSync.shared.onChange = { [weak self] _ in
            self?.load(showSpinner: false)
        }
        if canManageSongs {
            navigationItem.rightBarButtonItem = UIBarButtonItem(title: "新增歌曲",
                                                                style: .plain,
                                                                target: self,
                                                                action: #selector(addSongTapped))
        }

        guard AuthManager.shared.isLoggedIn else {
            notice.show("请先登录后再点歌", retryTitle: nil)
            updateNowSinging()
            return
        }
        load(showSpinner: true)
    }

    // MARK: - UI

    private func setupUI() {
        nowLabel.font = Theme.Font.bodyMedium
        nowLabel.textColor = Theme.Color.textPrimary
        nowLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(nowLabel)

        hintLabel.font = Theme.Font.caption
        hintLabel.textColor = Theme.Color.textTertiary
        hintLabel.numberOfLines = 0
        hintLabel.text = canManageSongs
            ? "点击歌曲点歌（按歌曲价格扣钻），左滑可编辑 / 删除歌曲"
            : "点击歌曲点歌（按歌曲价格扣钻）"
        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hintLabel)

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
        tableView.rowHeight = 76
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(RoomKTVSongCell.self,
                           forCellReuseIdentifier: RoomKTVSongCell.reuseID)
        tableView.register(RoomKTVOrderCell.self,
                           forCellReuseIdentifier: RoomKTVOrderCell.reuseID)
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
            nowLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            nowLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            nowLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            hintLabel.topAnchor.constraint(equalTo: nowLabel.bottomAnchor, constant: 4),
            hintLabel.leadingAnchor.constraint(equalTo: nowLabel.leadingAnchor),
            hintLabel.trailingAnchor.constraint(equalTo: nowLabel.trailingAnchor),

            segmentedControl.topAnchor.constraint(equalTo: hintLabel.bottomAnchor, constant: 10),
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

        updateNowSinging()
    }

    private var showingOrders: Bool { segmentedControl.selectedSegmentIndex == 1 }

    private var visibleSongCount: Int { songs.count }
    private var visibleOrderCount: Int { orders.count }

    // MARK: - 加载

    @objc private func pullToRefresh() {
        load(showSpinner: false)
    }

    @objc private func segmentChanged() {
        tableView.reloadData()
        updateNotice()
    }

    private func load(showSpinner: Bool) {
        guard AuthManager.shared.isLoggedIn else {
            updateNotice()
            return
        }
        requestId += 1
        let currentRequest = requestId
        if showSpinner { showLoading("加载歌单") }

        Task {
            do {
                let songResult = try await RoomExtrasService.fetchKTVSongs(roomId: roomId)
                let orderResult = try await RoomExtrasService.fetchKTVOrders(roomId: roomId)
                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    self.songs = songResult.items
                    self.orders = orderResult.items
                    self.tableView.reloadData()
                    self.updateNowSinging()
                    self.updateNotice()
                }
            } catch {
                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    self.showError(error)
                    if self.songs.isEmpty && self.orders.isEmpty {
                        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                        self.notice.show("加载 KTV 失败：\(message)")
                    } else {
                        self.updateNotice()
                    }
                }
            }
        }
    }

    private func refreshOrders() {
        Task {
            do {
                let result = try await RoomExtrasService.fetchKTVOrders(roomId: roomId)
                await MainActor.run {
                    self.orders = result.items
                    self.updateNowSinging()
                    if self.showingOrders {
                        self.tableView.reloadData()
                        self.updateNotice()
                    }
                }
            } catch {
                await MainActor.run { self.showError(error) }
            }
        }
    }

    private func refreshSongs() {
        Task {
            do {
                let result = try await RoomExtrasService.fetchKTVSongs(roomId: roomId)
                await MainActor.run {
                    self.songs = result.items
                    if !self.showingOrders {
                        self.tableView.reloadData()
                        self.updateNotice()
                    }
                }
            } catch {
                await MainActor.run { self.showError(error) }
            }
        }
    }

    private func updateNowSinging() {
        if let singing = orders.first(where: { $0.isSinging }) {
            nowLabel.text = "正在演唱：\(singing.originalName) · \(singing.userName)"
            nowLabel.textColor = Theme.Color.gold
        } else {
            nowLabel.text = "当前没有人在演唱"
            nowLabel.textColor = Theme.Color.textSecondary
        }
    }

    private func updateNotice() {
        guard AuthManager.shared.isLoggedIn else {
            notice.show("请先登录后再点歌", retryTitle: nil)
            return
        }
        if showingOrders {
            if orders.isEmpty {
                notice.show("还没有人点歌", retryTitle: "刷新")
            } else {
                notice.hide()
            }
        } else {
            if songs.isEmpty {
                notice.show("歌单为空，主播可以在右上角新增歌曲", retryTitle: "刷新")
            } else {
                notice.hide()
            }
        }
    }

    // MARK: - 点歌

    private func chooseSinger(for song: RoomKTVSong) {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        Task {
            do {
                let seats = try await SeatService.fetchSeats(roomId: roomId)
                let occupied = seats.filter { !$0.isEmpty }
                await MainActor.run {
                    if occupied.isEmpty {
                        self.presentManualSingerInput(for: song)
                    } else {
                        self.presentSeatPicker(seats: occupied, for: song)
                    }
                }
            } catch {
                await MainActor.run {
                    self.showError(error)
                    self.presentManualSingerInput(for: song)
                }
            }
        }
    }

    private func presentSeatPicker(seats: [SeatModel], for song: RoomKTVSong) {
        let sheet = UIAlertController(title: "选择演唱者", message: song.name, preferredStyle: .actionSheet)
        for seat in seats {
            guard let userId = seat.userId, !userId.isEmpty else { continue }
            let title = "\(seat.nickname.isEmpty ? "用户" : seat.nickname)（\(seat.index) 号麦）"
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                self?.confirmOrder(song: song, toUserId: userId, toName: seat.nickname.isEmpty ? "用户" : seat.nickname)
            })
        }
        sheet.addAction(UIAlertAction(title: "手动输入用户 ID", style: .default) { [weak self] _ in
            self?.presentManualSingerInput(for: song)
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        present(sheet, animated: true)
    }

    private func presentManualSingerInput(for song: RoomKTVSong) {
        let alert = UIAlertController(title: "输入演唱者用户 ID",
                                      message: "点歌：\(song.name)",
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "用户 ID"
            field.text = TokenStore.shared.userId
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "下一步", style: .default) { [weak self, weak alert] _ in
            let userId = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !userId.isEmpty else {
                self?.showToast("请输入用户 ID")
                return
            }
            self?.confirmOrder(song: song, toUserId: userId, toName: "用户 \(userId)")
        })
        present(alert, animated: true)
    }

    private func confirmOrder(song: RoomKTVSong, toUserId: String, toName: String) {
        guard !song.id.isEmpty, !toUserId.isEmpty else {
            showToast("点歌信息不完整")
            return
        }
        let alert = UIAlertController(
            title: "确认点歌",
            message: "\(song.name)\n演唱者：\(toName)\n价格：\(song.priceText)\n下单后将按价格扣钻。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "点歌", style: .default) { [weak self] _ in
            guard let self else { return }
            self.showLoading("点歌")
            Task {
                do {
                    try await RoomExtrasService.orderSong(roomId: self.roomId,
                                                          songId: song.id,
                                                          toUserId: toUserId)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("点歌成功")
                        self.refreshOrders()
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

    // MARK: - 演唱控制

    private func toggleSinging(_ order: RoomKTVOrder) {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let isStarting: Bool
        let actionTitle: String
        let prompt: String
        if order.isQueued {
            isStarting = true
            actionTitle = "开始演唱"
            prompt = "开始演唱《\(order.originalName)》？"
        } else if order.isSinging {
            isStarting = false
            actionTitle = "结束演唱"
            prompt = "结束《\(order.originalName)》的演唱？"
        } else {
            return
        }

        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: actionTitle, style: .default) { [weak self] _ in
            guard let self else { return }
            self.showLoading(actionTitle)
            Task {
                do {
                    if isStarting {
                        try await RoomExtrasService.startSinging(orderId: order.id)
                    } else {
                        try await RoomExtrasService.stopSinging(orderId: order.id)
                    }
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast(isStarting ? "已开始演唱" : "已结束演唱")
                        self.refreshOrders()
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

    private func promptRaisePrice(_ order: RoomKTVOrder) {
        let alert = UIAlertController(title: "给《\(order.originalName)》加价",
                                      message: "当前已加价 \(String(format: "%.0f", order.addIntegralNum)) 钻",
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "加价钻石数"
            field.keyboardType = .decimalPad
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "加价", style: .default) { [weak self, weak alert] _ in
            let text = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard let amount = Double(text), amount > 0 else {
                self?.showToast("请输入大于 0 的加价金额")
                return
            }
            guard let self else { return }
            self.showLoading("加价")
            Task {
                do {
                    try await RoomExtrasService.raiseSongPrice(orderId: order.id,
                                                              roomId: self.roomId,
                                                              amount: amount)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("加价成功")
                        self.refreshOrders()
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

    // MARK: - 歌曲管理

    @objc private func addSongTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        guard canManageSongs else { return }
        presentSongEditor(song: nil)
    }

    private func presentSongEditor(song: RoomKTVSong?) {
        guard canManageSongs else {
            showToast("仅房主/管理员可以管理歌单")
            return
        }
        let alert = UIAlertController(title: song == nil ? "新增歌曲" : "编辑歌曲",
                                      message: nil,
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "歌曲名称"
            field.text = song?.name
        }
        alert.addTextField { field in
            field.placeholder = "点歌价格（钻）"
            field.keyboardType = .decimalPad
            if let song { field.text = String(format: "%.0f", song.price) }
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let priceField = alert?.textFields?[1]
            let priceText = priceField?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else {
                self.showToast("请输入歌曲名称")
                return
            }
            guard let price = Double(priceText), price >= 0 else {
                self.showToast("请输入正确的价格")
                return
            }
            self.saveSong(song, name: name, price: price)
        })
        present(alert, animated: true)
    }

    private func saveSong(_ song: RoomKTVSong?, name: String, price: Double) {
        showLoading("保存歌曲")
        Task {
            do {
                if let song {
                    try await RoomExtrasService.editKTVSong(id: song.id,
                                                            roomId: roomId,
                                                            name: name,
                                                            price: price)
                } else {
                    try await RoomExtrasService.addKTVSong(roomId: roomId, name: name, price: price)
                }
                await MainActor.run {
                    self.hideLoading()
                    self.showToast("保存成功")
                    self.refreshSongs()
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func confirmDeleteSong(_ song: RoomKTVSong) {
        guard canManageSongs else { return }
        let alert = UIAlertController(title: "删除歌曲",
                                      message: "删除《\(song.name)》？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.showLoading("删除歌曲")
            Task {
                do {
                    try await RoomExtrasService.deleteKTVSong(id: song.id)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("删除成功")
                        self.refreshSongs()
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

extension RoomKTVViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        showingOrders ? visibleOrderCount : visibleSongCount
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if showingOrders {
            let cell = tableView.dequeueReusableCell(withIdentifier: RoomKTVOrderCell.reuseID,
                                                     for: indexPath)
            guard orders.indices.contains(indexPath.row),
                  let orderCell = cell as? RoomKTVOrderCell else { return cell }
            let order = orders[indexPath.row]
            orderCell.configure(order: order)
            orderCell.onAction = { [weak self] in self?.toggleSinging(order) }
            return orderCell
        } else {
            let cell = tableView.dequeueReusableCell(withIdentifier: RoomKTVSongCell.reuseID,
                                                     for: indexPath)
            guard songs.indices.contains(indexPath.row),
                  let songCell = cell as? RoomKTVSongCell else { return cell }
            songCell.configure(song: songs[indexPath.row])
            return songCell
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard !showingOrders, songs.indices.contains(indexPath.row) else { return }
        chooseSinger(for: songs[indexPath.row])
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath)
        -> UISwipeActionsConfiguration? {
        if showingOrders {
            guard orders.indices.contains(indexPath.row),
                  orders[indexPath.row].isQueued else { return nil }
            let order = orders[indexPath.row]
            let action = UIContextualAction(style: .normal, title: "加价") { [weak self] _, _, completion in
                completion(false)
                self?.promptRaisePrice(order)
            }
            action.backgroundColor = Theme.Color.gold
            return UISwipeActionsConfiguration(actions: [action])
        }

        guard canManageSongs, songs.indices.contains(indexPath.row) else { return nil }
        let song = songs[indexPath.row]

        let edit = UIContextualAction(style: .normal, title: "编辑") { [weak self] _, _, completion in
            completion(false)
            self?.presentSongEditor(song: song)
        }
        edit.backgroundColor = Theme.Color.brand

        let delete = UIContextualAction(style: .destructive, title: "删除") { [weak self] _, _, completion in
            completion(false)
            self?.confirmDeleteSong(song)
        }
        return UISwipeActionsConfiguration(actions: [edit, delete])
    }
}

// MARK: - 单元格

private final class RoomKTVSongCell: UITableViewCell {

    static let reuseID = "RoomKTVSongCell"

    private let nameLabel = UILabel()
    private let priceLabel = UILabel()
    private let chevronView = UIImageView(image: UIImage(systemName: "chevron.right"))

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        priceLabel.font = Theme.Font.caption
        priceLabel.textColor = Theme.Color.gold
        priceLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(priceLabel)

        chevronView.tintColor = Theme.Color.textTertiary
        chevronView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(chevronView)

        NSLayoutConstraint.activate([
            nameLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            nameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 18),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevronView.leadingAnchor, constant: -8),

            priceLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            priceLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),

            chevronView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            chevronView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            chevronView.widthAnchor.constraint(equalToConstant: 10)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(song: RoomKTVSong) {
        nameLabel.text = song.name
        priceLabel.text = "点歌价格：\(song.priceText)"
    }
}

private final class RoomKTVOrderCell: UITableViewCell {

    static let reuseID = "RoomKTVOrderCell"

    var onAction: (() -> Void)?

    private let nameLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let actionButton = UIButton(type: .system)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        subtitleLabel.font = Theme.Font.caption
        subtitleLabel.textColor = Theme.Color.textTertiary
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(subtitleLabel)

        actionButton.titleLabel?.font = Theme.Font.caption
        actionButton.setTitleColor(Theme.Color.brand, for: .normal)
        actionButton.layer.borderWidth = 1
        actionButton.layer.borderColor = Theme.Color.brand.cgColor
        actionButton.layer.cornerRadius = 14
        actionButton.addTarget(self, action: #selector(actionTapped), for: .touchUpInside)
        actionButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(actionButton)

        NSLayoutConstraint.activate([
            nameLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            nameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: actionButton.leadingAnchor, constant: -8),

            subtitleLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: actionButton.leadingAnchor, constant: -8),

            actionButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            actionButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            actionButton.widthAnchor.constraint(equalToConstant: 60),
            actionButton.heightAnchor.constraint(equalToConstant: 28)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onAction = nil
    }

    func configure(order: RoomKTVOrder) {
        nameLabel.text = order.originalName
        subtitleLabel.text = "\(order.subtitle) · \(order.priceText)"
        actionButton.setTitle(order.isQueued ? "开始" : (order.isSinging ? "结束" : "已完成"),
                              for: .normal)
        actionButton.isEnabled = !order.isFinished
        actionButton.alpha = order.isFinished ? 0.35 : 1
    }

    @objc private func actionTapped() {
        onAction?()
    }
}
