import UIKit

/// 语聊房竞拍 / 拍拍页。
///
/// 后端命名是 `pat`（拍拍），实际由 `RestDirectPatApplyController` 提供：
/// 申请列表、当前详情、排行榜、开始 / 结束 / 删除、发起，全部真实存在。
/// 观众可查看当前竞拍与排行榜；只有房主 / 管理员能开始、删除、提前结束。
/// Android 中「发起拍拍」对非房主可见（AddAuctionPop），这里对所有已登录用户开放。
final class RoomAuctionViewController: BaseViewController {

    private let roomId: String
    private let isHost: Bool
    private let isAdmin: Bool

    private var current: RoomAuctionItem?
    private var ranks: [RoomAuctionRank] = []
    private var applications: [RoomAuctionItem] = []
    private var requestId = 0
    private var hasAppeared = false

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let notice = RoomExtrasNoticeView()

    init(roomId: String, isHost: Bool, isAdmin: Bool) {
        self.roomId = roomId
        self.isHost = isHost
        self.isAdmin = isAdmin
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var isManager: Bool { isHost || isAdmin }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "竞拍 / 拍拍"
        setupUI()
        if AuthManager.shared.isLoggedIn {
            navigationItem.rightBarButtonItem = UIBarButtonItem(title: "发起竞拍",
                                                                style: .plain,
                                                                target: self,
                                                                action: #selector(createTapped))
        }
        if AuthManager.shared.isLoggedIn {
            load(showSpinner: true)
        } else {
            notice.show("请先登录后再查看竞拍", retryTitle: nil)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if hasAppeared, AuthManager.shared.isLoggedIn {
            load(showSpinner: false)
        }
        hasAppeared = true
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(RoomAuctionCurrentCell.self,
                           forCellReuseIdentifier: RoomAuctionCurrentCell.reuseID)
        tableView.register(RoomAuctionRankCell.self,
                           forCellReuseIdentifier: RoomAuctionRankCell.reuseID)
        tableView.register(RoomAuctionApplicationCell.self,
                           forCellReuseIdentifier: RoomAuctionApplicationCell.reuseID)
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "auctionAction")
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

    // MARK: - 加载

    @objc private func pullToRefresh() {
        load(showSpinner: false)
    }

    private func load(showSpinner: Bool) {
        guard AuthManager.shared.isLoggedIn else { return }
        requestId += 1
        let currentRequest = requestId
        if showSpinner { showLoading("加载竞拍") }

        Task {
            do {
                let detail = try await RoomExtrasService.fetchCurrentAuction(roomId: roomId)
                let applicationResult = try await RoomExtrasService.fetchAuctions(roomId: roomId)
                var rankItems: [RoomAuctionRank] = []
                if let detail {
                    rankItems = try await RoomExtrasService.fetchAuctionRanks(patApplyId: detail.id).items
                }
                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    self.current = detail
                    self.ranks = rankItems
                    self.applications = applicationResult.items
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
                    self.notice.show("加载竞拍失败：\(message)")
                    self.tableView.reloadData()
                }
            }
        }
    }

    // MARK: - 操作

    @objc private func createTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        navigationController?.pushViewController(RoomAuctionCreateViewController(roomId: roomId),
                                                 animated: true)
    }

    /// 出价：后端没有独立的「出价」接口，`RestDirectPatApplyController` 只负责
    /// 申请 / 开始 / 结束；竞拍数据来自 `zb_diamond_bill`，`GoodsServiceImpl.giveGift`
    /// 会在房间处于拍拍状态时把送给拍拍申请人的礼物自动记到 `pat_id` 上。
    /// 因此这里按 Android 实际链路，送出当前竞拍配置的那一份礼物给申请人。
    private func confirmBid() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        guard let current, !current.giftId.isEmpty, !current.userId.isEmpty else {
            showToast("当前竞拍信息不完整")
            return
        }
        let count = max(1, current.giftNum)
        if current.userId == TokenStore.shared.userId {
            showToast("不能给自己出价")
            return
        }

        let alert = UIAlertController(
            title: "确认出价",
            message: "将把「\(current.giftName) × \(count)」送给 \(current.userName)（约 \(String(format: "%.0f", current.integralNum)) 钻）作为出价。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "出价", style: .default) { [weak self] _ in
            guard let self else { return }
            let unitPrice = count > 0 ? current.integralNum / Double(count) : current.integralNum
            var dictionary: [String: Any] = [
                "id": current.giftId,
                "name": current.giftName,
                "price": unitPrice
            ]
            if let image = current.giftImage { dictionary["image"] = image }
            let gift = GiftItem(JSONObject(dictionary))

            self.showLoading("出价")
            Task {
                do {
                    _ = try await GiftService.send(gift: gift,
                                                   recipientId: current.userId,
                                                   count: count,
                                                   roomId: self.roomId)
                    GiftService.broadcast(gift: gift,
                                          recipientId: current.userId,
                                          count: count,
                                          roomId: self.roomId)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("出价成功")
                        self.load(showSpinner: false)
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

    private func confirmStopCurrent() {
        guard isManager else {
            showToast("仅房主/管理员可以结束竞拍")
            return
        }
        guard current != nil else { return }
        let alert = UIAlertController(title: "提前结束竞拍",
                                      message: "结束后本场竞拍将不再接受出价，确认？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "结束", style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.showLoading("结束竞拍")
            Task {
                do {
                    try await RoomExtrasService.stopAuction(roomId: self.roomId)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("已结束竞拍")
                        self.load(showSpinner: false)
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

    private func showActions(for application: RoomAuctionItem) {
        guard isManager else { return }
        guard application.isPending else { return }
        let sheet = UIAlertController(title: application.title,
                                      message: application.detailText,
                                      preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "开始竞拍", style: .default) { [weak self] _ in
            self?.startAuction(application)
        })
        sheet.addAction(UIAlertAction(title: "删除申请", style: .destructive) { [weak self] _ in
            self?.deleteAuction(application)
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        present(sheet, animated: true)
    }

    private func startAuction(_ application: RoomAuctionItem) {
        showLoading("开始竞拍")
        Task {
            do {
                try await RoomExtrasService.startAuction(patApplyId: application.id)
                await MainActor.run {
                    self.hideLoading()
                    self.showToast("竞拍已开始")
                    self.load(showSpinner: false)
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func deleteAuction(_ application: RoomAuctionItem) {
        showLoading("删除申请")
        Task {
            do {
                try await RoomExtrasService.deleteAuction(patApplyId: application.id)
                await MainActor.run {
                    self.hideLoading()
                    self.showToast("删除成功")
                    self.load(showSpinner: false)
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

// MARK: - Table

extension RoomAuctionViewController: UITableViewDataSource, UITableViewDelegate {

    private func sectionTitle(_ section: Int) -> String? {
        switch section {
        case 0:
            return "当前竞拍"
        case 1:
            return ranks.isEmpty ? nil : "竞拍排行"
        case 2:
            return applications.isEmpty ? nil : "竞拍申请"
        default:
            return nil
        }
    }

    func numberOfSections(in tableView: UITableView) -> Int {
        3
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0:
            if current == nil { return 1 }
            return isManager ? 3 : 2
        case 1:
            return ranks.count
        case 2:
            return applications.count
        default:
            return 0
        }
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        sectionTitle(section)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch indexPath.section {
        case 0:
            if indexPath.row == 0 {
                let cell = tableView.dequeueReusableCell(withIdentifier: RoomAuctionCurrentCell.reuseID,
                                                         for: indexPath)
                if let cell = cell as? RoomAuctionCurrentCell {
                    cell.configure(current: current)
                }
                return cell
            }
            let cell = tableView.dequeueReusableCell(withIdentifier: "auctionAction", for: indexPath)
            var config = cell.defaultContentConfiguration()
            if indexPath.row == 1, let current {
                config.text = "出价：\(current.giftName) × \(max(1, current.giftNum))"
                config.textProperties.color = Theme.Color.gold
            } else {
                config.text = "提前结束竞拍"
                config.textProperties.color = Theme.Color.live
            }
            cell.contentConfiguration = config
            cell.backgroundColor = .clear
            return cell

        case 1:
            let cell = tableView.dequeueReusableCell(withIdentifier: RoomAuctionRankCell.reuseID,
                                                     for: indexPath)
            if let cell = cell as? RoomAuctionRankCell, ranks.indices.contains(indexPath.row) {
                cell.configure(rank: ranks[indexPath.row], position: indexPath.row + 1)
            }
            return cell

        default:
            let cell = tableView.dequeueReusableCell(withIdentifier: RoomAuctionApplicationCell.reuseID,
                                                     for: indexPath)
            if let cell = cell as? RoomAuctionApplicationCell,
               applications.indices.contains(indexPath.row) {
                let item = applications[indexPath.row]
                cell.configure(item: item, showsActionHint: isManager && item.isPending)
            }
            return cell
        }
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        switch indexPath.section {
        case 0: return indexPath.row == 0 ? 136 : 52 // 竞拍详情 / 出价 / 结束
        case 1: return 56
        default: return 88
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch indexPath.section {
        case 0:
            if indexPath.row == 1 {
                confirmBid()
            } else if indexPath.row == 2 {
                confirmStopCurrent()
            }
        case 2:
            guard applications.indices.contains(indexPath.row) else { return }
            showActions(for: applications[indexPath.row])
        default:
            break
        }
    }
}

// MARK: - 当前竞拍

private final class RoomAuctionCurrentCell: UITableViewCell {

    static let reuseID = "RoomAuctionCurrentCell"

    private let titleLabel = UILabel()
    private let relationLabel = UILabel()
    private let giftLabel = UILabel()
    private let remainLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.numberOfLines = 2
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        relationLabel.font = Theme.Font.caption
        relationLabel.textColor = Theme.Color.textSecondary
        relationLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(relationLabel)

        giftLabel.font = Theme.Font.caption
        giftLabel.textColor = Theme.Color.textSecondary
        giftLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(giftLabel)

        remainLabel.font = Theme.Font.caption
        remainLabel.textColor = Theme.Color.gold
        remainLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(remainLabel)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            relationLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            relationLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            relationLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),

            giftLabel.topAnchor.constraint(equalTo: relationLabel.bottomAnchor, constant: 4),
            giftLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            giftLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),

            remainLabel.topAnchor.constraint(equalTo: giftLabel.bottomAnchor, constant: 6),
            remainLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            remainLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(current: RoomAuctionItem?) {
        guard let current else {
            titleLabel.text = "暂无进行中的竞拍"
            relationLabel.text = "房主或管理员开始一场竞拍后，这里会显示详情。"
            giftLabel.text = "也可以在「竞拍申请」里开始一笔申请。"
            remainLabel.text = nil
            return
        }
        titleLabel.text = current.title
        relationLabel.text = "关系：\(current.relationName) · 竞拍时长 \(current.auctionDuration) 分钟"
        giftLabel.text = "礼物：\(current.giftText) · 一口价 \(String(format: "%.0f", current.integralNum)) 钻"
        remainLabel.text = "剩余时间：\(current.remainText)"
    }
}

// MARK: - 排行

private final class RoomAuctionRankCell: UITableViewCell {

    static let reuseID = "RoomAuctionRankCell"

    private let positionLabel = UILabel()
    private let nameLabel = UILabel()
    private let amountLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        positionLabel.font = Theme.Font.number
        positionLabel.textColor = Theme.Color.gold
        positionLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(positionLabel)

        nameLabel.font = Theme.Font.body
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        amountLabel.font = Theme.Font.number
        amountLabel.textColor = Theme.Color.gold
        amountLabel.textAlignment = .right
        amountLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(amountLabel)

        NSLayoutConstraint.activate([
            positionLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            positionLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            positionLabel.widthAnchor.constraint(equalToConstant: 28),

            nameLabel.leadingAnchor.constraint(equalTo: positionLabel.trailingAnchor, constant: 8),
            nameLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: amountLabel.leadingAnchor, constant: -8),

            amountLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            amountLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(rank: RoomAuctionRank, position: Int) {
        positionLabel.text = "\(position)"
        nameLabel.text = rank.userName
        amountLabel.text = rank.amountText
    }
}

// MARK: - 申请

private final class RoomAuctionApplicationCell: UITableViewCell {

    static let reuseID = "RoomAuctionApplicationCell"

    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let statusLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        detailLabel.font = Theme.Font.caption
        detailLabel.textColor = Theme.Color.textTertiary
        detailLabel.numberOfLines = 2
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(detailLabel)

        statusLabel.font = Theme.Font.caption
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: statusLabel.leadingAnchor, constant: -8),

            detailLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            detailLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            detailLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            statusLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            statusLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(item: RoomAuctionItem, showsActionHint: Bool) {
        titleLabel.text = item.title
        var detail = item.detailText
        if showsActionHint {
            detail += " · 点击开始或删除"
        }
        detailLabel.text = detail
        statusLabel.text = item.statusText
        switch item.applyStatus {
        case 0:
            statusLabel.textColor = Theme.Color.gold
        case 1:
            statusLabel.textColor = Theme.Color.brand
        default:
            statusLabel.textColor = Theme.Color.textTertiary
        }
    }
}
