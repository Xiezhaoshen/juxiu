import UIKit

/// 直播间红包列表。对应安卓 `RoomRedPacketPop` / `GetRedPacketResultPop`:
/// - 列表:`direct/directRedEnvelope/selectList?directId=`
/// - 抢红包:`direct/redEnvelopeRecord/getRedPacket?redEnvelopeId=`
/// - 发红包:主播/观众都能发,`sendRedPacket`。
/// 点红包 → 口令红包先输入口令;抢到后弹金额。
final class RedPacketViewController: BaseViewController {

    private let roomId: String
    private let isAnchor: Bool

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()
    private let timerLabel = UILabel()
    private var timer: Timer?

    private var packets: [RedPacket] = []
    private var isLoading = false
    private var busyId: String?

    init(roomId: String, isAnchor: Bool = false) {
        self.roomId = roomId
        self.isAnchor = isAnchor
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        timer?.invalidate()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "房间红包"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "发红包", style: .plain, target: self, action: #selector(sendTapped)
        )
        setupUI()
        startTimer()
        load()
    }

    private func setupUI() {
        timerLabel.font = Theme.Font.footnote
        timerLabel.textColor = Theme.Color.textSecondary
        timerLabel.textAlignment = .center
        timerLabel.text = "—"
        timerLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(timerLabel)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 92
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(RedPacketCell.self, forCellReuseIdentifier: RedPacketCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.text = "房间里还没有红包"
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            timerLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            timerLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            timerLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            tableView.topAnchor.constraint(equalTo: timerLabel.bottomAnchor, constant: 4),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.updateCountdown()
        }
    }

    private func updateCountdown() {
        let active = packets.filter { !$0.isExpired() }
        timerLabel.text = active.isEmpty
            ? "暂无进行中的红包"
            : "进行中 \(active.count) 个红包 · 倒计时每秒刷新"
        // 只刷新可见的红包剩余时间。
        if !packets.isEmpty {
            tableView.visibleCells.compactMap { $0 as? RedPacketCell }.forEach { cell in
                cell.refreshCountdown()
            }
        }
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        load()
    }

    private func load() {
        guard AuthManager.shared.isLoggedIn else {
            refreshControl.endRefreshing()
            return
        }
        guard !isLoading else {
            refreshControl.endRefreshing()
            return
        }
        isLoading = true
        Task {
            do {
                let packets = try await RedPacketService.fetchList(roomId: roomId)
                await MainActor.run {
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.packets = packets
                    self.emptyLabel.isHidden = !packets.isEmpty
                    self.tableView.reloadData()
                    self.updateCountdown()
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

    // MARK: - 发送

    @objc private func sendTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let controller = RedPacketSendViewController(roomId: roomId)
        controller.onSent = { [weak self] in
            self?.load()
        }
        let nav = UINavigationController(rootViewController: controller)
        present(nav, animated: true)
    }

    // MARK: - 抢红包

    private func grab(_ packet: RedPacket) {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        guard !packet.isExpired() else {
            showToast("红包已过期")
            return
        }
        guard busyId == nil else { return }

        if packet.isPasswordMode {
            let alert = UIAlertController(title: "口令红包", message: "请输入红包口令", preferredStyle: .alert)
            alert.addTextField { field in
                field.placeholder = "红包口令"
                field.autocapitalizationType = .none
            }
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            alert.addAction(UIAlertAction(title: "拆红包", style: .default) { [weak self, weak alert] _ in
                let input = alert?.textFields?.first?.text ?? ""
                guard RedPacketValidator.validatePassword(input, expected: packet.command) else {
                    self?.showToast("口令不正确")
                    return
                }
                self?.performGrab(packet)
            })
            present(alert, animated: true)
            return
        }
        performGrab(packet)
    }

    private func performGrab(_ packet: RedPacket) {
        busyId = packet.id
        Task {
            do {
                let amount = try await RedPacketService.grab(id: packet.id)
                await MainActor.run {
                    self.busyId = nil
                    if amount > 0 {
                        self.showGrabResult(amount: amount)
                        self.load()
                    } else {
                        self.showToast("手慢了，红包已被抢完")
                    }
                }
            } catch {
                await MainActor.run {
                    self.busyId = nil
                    self.showError(error)
                }
            }
        }
    }

    private func showGrabResult(amount: Double) {
        let alert = UIAlertController(
            title: "恭喜抢到红包",
            message: "\(String(format: "%.2f", amount)) 星币已到账",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "好", style: .default))
        present(alert, animated: true)
    }
}

extension RedPacketViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        packets.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: RedPacketCell.reuseID,
                                                for: indexPath)
        if let cell = cell as? RedPacketCell, packets.indices.contains(indexPath.row) {
            cell.configure(with: packets[indexPath.row])
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard packets.indices.contains(indexPath.row) else { return }
        let packet = packets[indexPath.row]
        let alert = UIAlertController(title: "红包", message: packet.methodTitle, preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "抢红包", style: .default) { [weak self] _ in
            self?.grab(packet)
        })
        alert.addAction(UIAlertAction(title: "查看领取记录", style: .default) { [weak self] _ in
            self?.showDetails(packet)
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let popover = alert.popoverPresentationController {
            popover.sourceView = tableView
            popover.sourceRect = tableView.rectForRow(at: indexPath)
            popover.permittedArrowDirections = []
        }
        present(alert, animated: true)
    }
}

extension RedPacketViewController {

    private func showDetails(_ packet: RedPacket) {
        showLoading("加载领取记录")
        Task {
            do {
                let details = try await RedPacketService.fetchDetails(envelopeId: packet.id)
                await MainActor.run {
                    self.hideLoading()
                    let message = details.isEmpty
                        ? "还没有人领取"
                        : details.map { "\($0.nickname)  \(String(format: "%.2f", $0.amount))" }
                            .joined(separator: "\n")
                    let alert = UIAlertController(title: "领取记录",
                                                  message: message,
                                                  preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "知道了", style: .default))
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
}

private final class RedPacketCell: UITableViewCell {

    static let reuseID = "RedPacketCell"

    private let packet = UIView()
    private let methodLabel = UILabel()
    private let amountLabel = UILabel()
    private let countLabel = UILabel()
    private let timeLabel = UILabel()
    private var currentPacket: RedPacket?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        packet.backgroundColor = UIColor(hex: 0xB4291E)
        packet.layer.cornerRadius = Theme.Metric.cornerMedium
        packet.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(packet)

        methodLabel.font = Theme.Font.bodyMedium
        methodLabel.textColor = .white
        methodLabel.translatesAutoresizingMaskIntoConstraints = false
        packet.addSubview(methodLabel)

        amountLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 20, weight: .bold)
        amountLabel.textColor = UIColor(hex: 0xFFD98A)
        amountLabel.translatesAutoresizingMaskIntoConstraints = false
        packet.addSubview(amountLabel)

        countLabel.font = Theme.Font.footnote
        countLabel.textColor = UIColor(white: 1, alpha: 0.85)
        countLabel.translatesAutoresizingMaskIntoConstraints = false
        packet.addSubview(countLabel)

        timeLabel.font = Theme.Font.footnote
        timeLabel.textColor = UIColor(white: 1, alpha: 0.75)
        timeLabel.textAlignment = .right
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        packet.addSubview(timeLabel)

        NSLayoutConstraint.activate([
            packet.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            packet.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            packet.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            packet.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),

            methodLabel.topAnchor.constraint(equalTo: packet.topAnchor, constant: 12),
            methodLabel.leadingAnchor.constraint(equalTo: packet.leadingAnchor, constant: 14),
            methodLabel.trailingAnchor.constraint(lessThanOrEqualTo: timeLabel.leadingAnchor, constant: -8),

            amountLabel.topAnchor.constraint(equalTo: methodLabel.bottomAnchor, constant: 4),
            amountLabel.leadingAnchor.constraint(equalTo: methodLabel.leadingAnchor),

            countLabel.topAnchor.constraint(equalTo: amountLabel.bottomAnchor, constant: 2),
            countLabel.leadingAnchor.constraint(equalTo: methodLabel.leadingAnchor),

            timeLabel.trailingAnchor.constraint(equalTo: packet.trailingAnchor, constant: -14),
            timeLabel.centerYAnchor.constraint(equalTo: packet.centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with packet: RedPacket) {
        currentPacket = packet
        methodLabel.text = packet.methodTitle
        amountLabel.text = String(format: "%.2f", packet.integralNum)
        countLabel.text = "\(packet.quantity) 个 · 来自 \(packet.nickname)"
        refreshCountdown()
    }

    func refreshCountdown() {
        guard let packet = currentPacket else { return }
        let remaining = packet.remainingSeconds()
        if packet.isExpired() {
            timeLabel.text = "已过期"
            self.packet.alpha = 0.55
        } else {
            let minutes = remaining / 60
            let seconds = remaining % 60
            timeLabel.text = String(format: "%02d:%02d", minutes, seconds)
            self.packet.alpha = 1
        }
    }
}
