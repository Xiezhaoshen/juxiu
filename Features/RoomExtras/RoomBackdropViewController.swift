import UIKit

/// 房间背景选择页。
///
/// 接口：`direct/directSeeding/backdropList`（POST）与
/// `direct/directSeeding/setBackdrop`（POST）。
/// 只有房主能设置；非房主可以查看列表与当前选中项，但按钮会被禁用。
final class RoomBackdropViewController: BaseViewController {

    private let roomId: String
    private let isHost: Bool

    private var currentId: String?
    private var selectedId: String?
    private var backdrops: [RoomBackdrop] = []

    private var page = 1
    private let pageSize = 30
    private var hasMore = false
    private var isLoading = false
    private var requestId = 0

    var onApplied: ((RoomBackdrop) -> Void)?

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let bottomBar = UIView()
    private let statusLabel = UILabel()
    private let applyButton = UIButton(type: .system)
    private let notice = RoomExtrasNoticeView()

    init(roomId: String, currentBackdropId: String?, isHost: Bool) {
        self.roomId = roomId
        self.isHost = isHost
        if let currentBackdropId, !currentBackdropId.isEmpty {
            self.currentId = currentBackdropId
            self.selectedId = currentBackdropId
        }
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "房间背景"
        setupUI()

        guard AuthManager.shared.isLoggedIn else {
            notice.show("请先登录后再查看和设置房间背景", retryTitle: nil)
            refreshApplyState()
            return
        }
        load(reset: true)
    }

    // MARK: - UI

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 88
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(RoomBackdropCell.self,
                           forCellReuseIdentifier: RoomBackdropCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        bottomBar.backgroundColor = Theme.Color.surface
        bottomBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bottomBar)

        statusLabel.font = Theme.Font.caption
        statusLabel.textColor = Theme.Color.textSecondary
        statusLabel.numberOfLines = 0
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        bottomBar.addSubview(statusLabel)

        applyButton.setTitle("设为背景", for: .normal)
        applyButton.titleLabel?.font = Theme.Font.bodyMedium
        applyButton.setTitleColor(.white, for: .normal)
        applyButton.backgroundColor = Theme.Color.brand
        applyButton.layer.cornerRadius = 18
        applyButton.addTarget(self, action: #selector(applyTapped), for: .touchUpInside)
        applyButton.translatesAutoresizingMaskIntoConstraints = false
        bottomBar.addSubview(applyButton)

        notice.translatesAutoresizingMaskIntoConstraints = false
        notice.isHidden = true
        notice.onRetry = { [weak self] in self?.load(reset: true) }
        view.addSubview(notice)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: bottomBar.topAnchor),

            bottomBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            statusLabel.topAnchor.constraint(equalTo: bottomBar.topAnchor, constant: 12),
            statusLabel.leadingAnchor.constraint(equalTo: bottomBar.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: applyButton.leadingAnchor, constant: -12),
            statusLabel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),

            applyButton.centerYAnchor.constraint(equalTo: statusLabel.centerYAnchor),
            applyButton.trailingAnchor.constraint(equalTo: bottomBar.trailingAnchor, constant: -16),
            applyButton.widthAnchor.constraint(equalToConstant: 110),
            applyButton.heightAnchor.constraint(equalToConstant: 36),

            notice.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            notice.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            notice.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])

        refreshApplyState()
    }

    // MARK: - 加载

    @objc private func pullToRefresh() {
        load(reset: true)
    }

    private func load(reset: Bool) {
        guard AuthManager.shared.isLoggedIn else { return }
        if !reset, (isLoading || !hasMore) { return }
        if reset {
            requestId += 1
            page = 1
            hasMore = false
        }
        let currentRequest = requestId
        let targetPage = reset ? 1 : page + 1
        isLoading = true
        if reset, backdrops.isEmpty {
            showLoading("加载背景")
        }

        Task {
            do {
                let result = try await RoomExtrasService.fetchBackdrops(page: targetPage,
                                                                        pageSize: pageSize)
                var fetchedCurrent = currentId
                if reset, fetchedCurrent == nil {
                    do {
                        fetchedCurrent = try await RoomExtrasService.fetchCurrentBackdropId(roomId: roomId)
                    } catch {
                        // 当前背景只是辅助信息，失败不影响列表；列表加载结果照常展示。
                        Log.warn("读取当前背景失败: \(error.localizedDescription)")
                    }
                }

                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.isLoading = false
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    if reset {
                        self.backdrops = result.items
                        self.page = 1
                        if self.currentId == nil {
                            self.currentId = fetchedCurrent
                            self.selectedId = fetchedCurrent
                        }
                    } else {
                        self.backdrops.append(contentsOf: result.items)
                        self.page = targetPage
                    }
                    self.hasMore = result.items.count >= self.pageSize
                    self.notice.hide()
                    if self.backdrops.isEmpty {
                        self.notice.show("暂无可用房间背景", retryTitle: "刷新")
                    }
                    self.tableView.reloadData()
                    self.refreshApplyState()
                }
            } catch {
                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.isLoading = false
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    self.showError(error)
                    if self.backdrops.isEmpty {
                        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                        self.notice.show("加载背景失败：\(message)")
                    } else {
                        self.statusLabel.text = "加载失败：\(error.localizedDescription)"
                        self.statusLabel.textColor = Theme.Color.live
                    }
                }
            }
        }
    }

    // MARK: - 设置

    private func refreshApplyState() {
        let canApply = isHost && selectedId != nil && selectedId != currentId
        applyButton.isEnabled = canApply
        applyButton.alpha = canApply ? 1 : 0.4
        statusLabel.textColor = Theme.Color.textSecondary

        if !AuthManager.shared.isLoggedIn {
            statusLabel.text = "请先登录"
            applyButton.isEnabled = false
            return
        }
        if !isHost {
            statusLabel.text = "仅主播可设置房间背景"
            applyButton.isEnabled = false
            return
        }
        if currentId == nil && selectedId == nil {
            statusLabel.text = "请选择一张背景"
        } else if selectedId == nil {
            statusLabel.text = "请选择一张背景"
        } else if selectedId == currentId {
            statusLabel.text = "当前正在使用该背景"
        } else if let selected = backdrops.first(where: { $0.id == selectedId }) {
            statusLabel.text = "已选择：\(selected.name)"
        } else {
            statusLabel.text = "已选择新的背景"
        }
    }

    @objc private func applyTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        guard isHost else {
            showToast("仅主播可设置房间背景")
            return
        }
        guard let selectedId, !selectedId.isEmpty else {
            showToast("请选择一张背景")
            return
        }
        guard selectedId != currentId else {
            showToast("当前已使用该背景")
            return
        }

        showLoading("设置背景")
        Task {
            do {
                try await RoomExtrasService.setBackdrop(roomId: roomId, backdropId: selectedId)
                await MainActor.run {
                    self.hideLoading()
                    self.currentId = selectedId
                    self.statusLabel.text = "背景已设置"
                    self.statusLabel.textColor = Theme.Color.success
                    if let backdrop = self.backdrops.first(where: { $0.id == selectedId }) {
                        self.onApplied?(backdrop)
                    }
                    self.tableView.reloadData()
                    self.refreshApplyState()
                    self.showToast("设置成功")
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                    // 常驻错误提示，避免 toast 消失后用户不知道刚才失败了。
                    let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    self.statusLabel.text = "设置失败：\(message)"
                    self.statusLabel.textColor = Theme.Color.live
                }
            }
        }
    }
}

// MARK: - Table

extension RoomBackdropViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        backdrops.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: RoomBackdropCell.reuseID,
                                                 for: indexPath)
        if let cell = cell as? RoomBackdropCell, backdrops.indices.contains(indexPath.row) {
            let backdrop = backdrops[indexPath.row]
            cell.configure(backdrop: backdrop,
                           isCurrent: backdrop.id == currentId,
                           isSelected: backdrop.id == selectedId)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard backdrops.indices.contains(indexPath.row) else { return }
        guard isHost else {
            showToast("仅主播可设置房间背景")
            return
        }
        selectedId = backdrops[indexPath.row].id
        tableView.reloadData()
        refreshApplyState()
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        guard hasMore, !isLoading, indexPath.row >= backdrops.count - 3 else { return }
        load(reset: false)
    }
}

// MARK: - 背景单元格

private final class RoomBackdropCell: UITableViewCell {

    static let reuseID = "RoomBackdropCell"

    private let coverView = UIImageView()
    private let nameLabel = UILabel()
    private let badgeLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        coverView.contentMode = .scaleAspectFill
        coverView.clipsToBounds = true
        coverView.layer.cornerRadius = 10
        coverView.backgroundColor = Theme.Color.surfaceElevated
        coverView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(coverView)

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        badgeLabel.font = Theme.Font.caption
        badgeLabel.textColor = Theme.Color.brand
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(badgeLabel)

        NSLayoutConstraint.activate([
            coverView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            coverView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            coverView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            coverView.widthAnchor.constraint(equalToConstant: 120),

            nameLabel.leadingAnchor.constraint(equalTo: coverView.trailingAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -16),
            nameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 22),

            badgeLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            badgeLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 6)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(backdrop: RoomBackdrop, isCurrent: Bool, isSelected: Bool) {
        coverView.setImage(url: backdrop.imageURL.flatMap(URL.init(string:)))
        nameLabel.text = backdrop.name

        if isCurrent {
            badgeLabel.text = "当前使用中"
            badgeLabel.textColor = Theme.Color.success
        } else if isSelected {
            badgeLabel.text = "已选择"
            badgeLabel.textColor = Theme.Color.brand
        } else {
            badgeLabel.text = " "
            badgeLabel.textColor = .clear
        }
    }
}
