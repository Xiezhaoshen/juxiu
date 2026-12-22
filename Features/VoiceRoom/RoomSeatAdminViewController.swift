import UIKit

/// 麦位管理(房主 / 管理员)。
///
/// 补齐安卓 1.2.5 里仍由 `direct/directSeeding/*` 提供的麦位接口:
/// - `houseSeat` 主持人上麦
/// - `naplesSeat` 邀请用户上麦
/// - `userSeatAudit` 上麦申请审核(沿用 `ApplyAuditSheet`)
/// - `closedCamera` 聊天室摄像头开关
/// - `direct/directWheat/getRadio` + `buyWheat` 电台麦位购买
final class RoomSeatAdminViewController: BaseViewController {

    private let roomId: String
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var seats: [SeatModel] = []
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
        title = "麦位管理"
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(title: "上麦申请", style: .plain, target: self, action: #selector(applicationsTapped)),
            UIBarButtonItem(title: "邀请用户", style: .plain, target: self, action: #selector(inviteTapped))
        ]
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "电台麦位",
            style: .plain,
            target: self,
            action: #selector(radioTapped)
        )
        setupUI()
        load()
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "seat")
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "暂无麦位"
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
                let items = try await SeatService.fetchSeats(roomId: roomId)
                await MainActor.run {
                    self.isLoading = false
                    self.seats = items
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

    @objc private func applicationsTapped() {
        let sheet = ApplyAuditSheet(roomId: roomId)
        sheet.present(in: view)
    }

    @objc private func inviteTapped() {
        guard !isMutating else { return }
        showLoading("读取观众")
        Task {
            do {
                let viewers = try await RoomManageService.fetchViewers(roomId: roomId)
                await MainActor.run {
                    self.hideLoading()
                    let candidates = viewers.filter { !$0.userId.isEmpty }
                    guard !candidates.isEmpty else {
                        self.showToast("当前没有可邀请的观众")
                        return
                    }
                    let alert = UIAlertController(title: "邀请上麦", message: nil, preferredStyle: .actionSheet)
                    for viewer in candidates {
                        alert.addAction(UIAlertAction(title: viewer.nickname, style: .default) { [weak self] _ in
                            self?.invite(viewer)
                        })
                    }
                    alert.addAction(UIAlertAction(title: "取消", style: .cancel))
                    if let popover = alert.popoverPresentationController {
                        popover.sourceView = self.view
                        popover.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.midY, width: 1, height: 1)
                        popover.permittedArrowDirections = []
                    }
                    self.present(alert, animated: true)
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func invite(_ viewer: RoomViewer) {
        guard !isMutating else { return }
        isMutating = true
        showLoading("邀请中")
        Task {
            do {
                try await SeatService.inviteToSeat(roomId: roomId, userId: viewer.userId)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("已发送上麦邀请")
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

    @objc private func radioTapped() {
        guard !isMutating else { return }
        let candidates = seats.filter { !$0.wheatId.isEmpty }
        guard !candidates.isEmpty else {
            showToast("没有可购买的麦位")
            return
        }
        let alert = UIAlertController(title: "购买电台麦位", message: nil, preferredStyle: .actionSheet)
        for seat in candidates {
            alert.addAction(UIAlertAction(title: "\(seat.index) 号麦", style: .default) { [weak self] _ in
                self?.loadRadioInfo(seat)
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

    private func loadRadioInfo(_ seat: SeatModel) {
        guard !isMutating else { return }
        isMutating = true
        showLoading("读取价格")
        Task {
            do {
                let info = try await SeatService.fetchRadioInfo(roomId: roomId,
                                                                barleyNum: seat.index,
                                                                wheatId: seat.wheatId)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    let alert = UIAlertController(
                        title: "购买 \(seat.index) 号麦",
                        message: "是否支付 \(info.price) 星币购买 \(info.duration) 天？",
                        preferredStyle: .alert
                    )
                    alert.addAction(UIAlertAction(title: "取消", style: .cancel))
                    alert.addAction(UIAlertAction(title: "确定", style: .default) { [weak self] _ in
                        self?.buyWheat(seat)
                    })
                    self.present(alert, animated: true)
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

    private func buyWheat(_ seat: SeatModel) {
        guard !isMutating else { return }
        isMutating = true
        showLoading("购买中")
        Task {
            do {
                try await SeatService.buyWheat(roomId: roomId, wheatId: seat.wheatId)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("购买成功")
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

    @objc private func seatTapped(_ sender: UIButton) {
        guard !isMutating, seats.indices.contains(sender.tag) else { return }
        let seat = seats[sender.tag]
        guard seat.isEmpty else {
            showToast("该麦位已有人")
            return
        }
        guard !seat.wheatId.isEmpty else {
            showToast("麦位数据缺少 ID")
            return
        }
        isMutating = true
        showLoading("上麦中")
        Task {
            do {
                try await SeatService.hostSeat(roomId: roomId, seatNum: seat.index)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("已上麦")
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

    @objc private func cameraTapped(_ sender: UIButton) {
        guard !isMutating, seats.indices.contains(sender.tag) else { return }
        let seat = seats[sender.tag]
        guard !seat.wheatId.isEmpty else {
            showToast("麦位数据缺少 ID")
            return
        }
        isMutating = true
        showLoading("处理中")
        Task {
            do {
                try await SeatService.toggleCamera(wheatId: seat.wheatId)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("摄像头状态已切换")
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

extension RoomSeatAdminViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        seats.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "seat", for: indexPath)
        guard seats.indices.contains(indexPath.row) else { return cell }
        let seat = seats[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = "\(seat.index) 号麦" + (seat.nickname.isEmpty ? "" : " · \(seat.nickname)")
        content.secondaryText = seat.isEmpty ? "空麦" : (seat.isCameraOn ? "摄像头已开" : "摄像头已关")
        content.textProperties.font = Theme.Font.body
        content.textProperties.color = Theme.Color.textPrimary
        content.secondaryTextProperties.font = Theme.Font.caption
        content.secondaryTextProperties.color = Theme.Color.textTertiary
        cell.contentConfiguration = content
        cell.backgroundColor = .clear

        let button = UIButton(type: .system)
        button.tag = indexPath.row
        if seat.isEmpty {
            button.setTitle("上麦", for: .normal)
            button.setTitleColor(Theme.Color.brand, for: .normal)
            button.addTarget(self, action: #selector(seatTapped(_:)), for: .touchUpInside)
        } else {
            button.setTitle("摄像头", for: .normal)
            button.setTitleColor(Theme.Color.textPrimary, for: .normal)
            button.addTarget(self, action: #selector(cameraTapped(_:)), for: .touchUpInside)
        }
        button.titleLabel?.font = Theme.Font.caption
        cell.accessoryView = button
        return cell
    }
}
