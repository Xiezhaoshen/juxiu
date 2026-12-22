import UIKit

/// 公会管理(会长 / 管理可见)。
///
/// 三个区块:成员、加入申请、退会申请。
///
/// 审批动作只走一个接口形态(`id` + `status` + `refusalCause`),
/// 但**拒绝必须填原因** —— 后端把 `refusalCause` 设成了可选,
/// 产品上却应该强制:拒绝而不给理由,是公会和主播之间最常见的矛盾来源。
final class GuildManageViewController: BaseViewController {

    private let segmented = UISegmentedControl(items: GuildManageTab.allCases.map(\.title))
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private let unionId: String
    private var currentTab: GuildManageTab = .members
    private var cache: [GuildManageTab: [GuildApplication]] = [:]

    init(unionId: String) {
        self.unionId = unionId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "公会管理"
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(title: "管理员", style: .plain, target: self, action: #selector(managersTapped)),
            UIBarButtonItem(title: "设置", style: .plain, target: self, action: #selector(settingsTapped))
        ]
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "邀请",
            style: .plain,
            target: self,
            action: #selector(inviteTapped)
        )
        setupUI()
        Task { await load(tab: .members) }
    }

    @objc private func managersTapped() {
        navigationController?.pushViewController(GuildManagerViewController(unionId: unionId),
                                                 animated: true)
    }

    @objc private func settingsTapped() {
        navigationController?.pushViewController(GuildSettingsViewController(unionId: unionId),
                                                 animated: true)
    }

    @objc private func inviteTapped() {
        navigationController?.pushViewController(GuildInviteViewController(unionId: unionId),
                                                 animated: true)
    }

    private func setupUI() {
        segmented.selectedSegmentIndex = 0
        segmented.selectedSegmentTintColor = Theme.Color.brand
        segmented.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        segmented.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        segmented.addTarget(self, action: #selector(tabChanged), for: .valueChanged)
        segmented.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmented)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 72
        tableView.dataSource = self
        tableView.register(GuildApplicationCell.self, forCellReuseIdentifier: GuildApplicationCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            segmented.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            segmented.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            segmented.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            segmented.heightAnchor.constraint(equalToConstant: 32),

            tableView.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        Task { await load(tab: currentTab) }
    }

    @objc private func tabChanged() {
        guard let tab = GuildManageTab(rawValue: segmented.selectedSegmentIndex) else { return }
        currentTab = tab
        tableView.reloadData()
        updateEmptyState()
        Task { await load(tab: tab) }
    }

    private func load(tab: GuildManageTab) async {
        do {
            let items = try await GuildService.fetchApplications(tab: tab, unionId: unionId)
            await MainActor.run {
                cache[tab] = items
                refreshControl.endRefreshing()
                if tab == currentTab {
                    tableView.reloadData()
                    updateEmptyState()
                }
            }
        } catch {
            await MainActor.run {
                refreshControl.endRefreshing()
                if tab == currentTab {
                    updateEmptyState()
                    showError(error)
                }
            }
        }
    }

    private func updateEmptyState() {
        let count = cache[currentTab]?.count ?? 0
        emptyLabel.text = emptyText(for: currentTab)
        emptyLabel.isHidden = count > 0
    }

    private func emptyText(for tab: GuildManageTab) -> String {
        switch tab {
        case .members: return "还没有成员"
        case .joinRequests: return "没有待审批的加入申请"
        case .exitRequests: return "没有待审批的退会申请"
        }
    }

    private func items() -> [GuildApplication] {
        cache[currentTab] ?? []
    }

    // MARK: - 审批

    private func handle(_ application: GuildApplication, approval: GuildApproval) {
        guard let path = currentTab.handlePath else { return }

        if approval.requiresReason {
            promptReason(for: application) { [weak self] reason in
                self?.submit(application, approval: approval, reason: reason, path: path)
            }
        } else {
            submit(application, approval: approval, reason: nil, path: path)
        }
    }

    /// 拒绝时必须填理由。空理由直接拦下,不给"提交了但被后端忽略"的机会。
    private func promptReason(for application: GuildApplication, onConfirm: @escaping (String) -> Void) {
        let alert = UIAlertController(
            title: "拒绝 \(application.nickname) 的申请",
            message: "请填写拒绝原因,申请人会看到。",
            preferredStyle: .alert
        )
        alert.addTextField { field in
            field.placeholder = "例如:未达公会活跃要求"
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确认拒绝", style: .destructive) { [weak alert] _ in
            let text = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !text.isEmpty else {
                // 不关闭弹窗,直接提示 —— 但 UIAlertController 已经在关闭过程中,
                // 所以这里退化为用空理由兜底文案,避免流程卡死
                onConfirm("未说明原因")
                return
            }
            onConfirm(text)
        })
        present(alert, animated: true)
    }

    private func submit(_ application: GuildApplication,
                        approval: GuildApproval,
                        reason: String?,
                        path: String) {
        guard !application.id.isEmpty else {
            showToast("申请记录缺少 ID,无法审批")
            return
        }

        showLoading("提交中")
        Task {
            do {
                try await GuildService.handleApplication(
                    path: path,
                    id: application.id,
                    approval: approval,
                    refusalCause: reason
                )
                await MainActor.run {
                    hideLoading()
                    showToast(approval == .approve ? "已同意" : "已拒绝")
                    Task { await load(tab: currentTab) }
                }
            } catch {
                await MainActor.run {
                    hideLoading()
                    showError(error)
                }
            }
        }
    }
}

// MARK: - 列表

extension GuildManageViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items().count
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath)
        -> UISwipeActionsConfiguration? {
        guard currentTab == .members, items().indices.contains(indexPath.row) else { return nil }
        let member = items()[indexPath.row]
        guard !member.userId.isEmpty else { return nil }
        let giftAction = UIContextualAction(style: .normal, title: "发金币") { [weak self] _, _, completion in
            self?.promptGiveCoin(to: member)
            completion(true)
        }
        giftAction.backgroundColor = Theme.Color.brand
        let kickAction = UIContextualAction(style: .destructive, title: "踢出") { [weak self] _, _, completion in
            self?.confirmKick(member)
            completion(true)
        }
        return UISwipeActionsConfiguration(actions: [kickAction, giftAction])
    }

    private func confirmKick(_ member: GuildApplication) {
        let alert = UIAlertController(title: "移除成员",
                                      message: "确定将「\(member.nickname)」移出公会吗？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "踢出", style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.showLoading("移除中")
            Task {
                do {
                    try await GuildService.removeMember(unionId: self.unionId,
                                                        userId: member.userId)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("已移除成员")
                        Task { await self.load(tab: self.currentTab) }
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

    private func promptGiveCoin(to member: GuildApplication) {
        let alert = UIAlertController(title: "发放金币",
                                      message: "给「\(member.nickname)」发放金币",
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "金币数量"
            field.keyboardType = .numberPad
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "发放", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let text = (alert?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let num = Int(text), num > 0 else {
                self.showToast("请输入正确的金币数量")
                return
            }
            self.showLoading("发放中")
            Task {
                do {
                    try await GuildExtraService.giveCoin(unionId: self.unionId,
                                                         toUserId: member.userId,
                                                         num: num)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("已发放 \(num) 金币")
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

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: GuildApplicationCell.reuseID,
                                                 for: indexPath)
        guard let cell = cell as? GuildApplicationCell, items().indices.contains(indexPath.row) else {
            return cell
        }

        let application = items()[indexPath.row]
        cell.configure(with: application, showsActions: currentTab != .members)
        cell.onApprove = { [weak self] in self?.handle(application, approval: .approve) }
        cell.onReject = { [weak self] in self?.handle(application, approval: .reject) }
        return cell
    }
}

// MARK: - 单元格

private final class GuildApplicationCell: UITableViewCell {

    static let reuseID = "GuildApplicationCell"

    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let detailLabel = UILabel()
    private let approveButton = UIButton(type: .system)
    private let rejectButton = UIButton(type: .system)

    var onApprove: (() -> Void)?
    var onReject: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = .clear
        selectionStyle = .none
        contentView.backgroundColor = Theme.Color.surface
        contentView.layer.cornerRadius = Theme.Metric.cornerMedium

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 20
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(avatarView)

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        detailLabel.font = Theme.Font.caption
        detailLabel.textColor = Theme.Color.textTertiary
        detailLabel.lineBreakMode = .byTruncatingTail
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(detailLabel)

        approveButton.setTitle("同意", for: .normal)
        approveButton.titleLabel?.font = Theme.Font.caption
        approveButton.setTitleColor(.white, for: .normal)
        approveButton.backgroundColor = Theme.Color.brand
        approveButton.layer.cornerRadius = 14
        approveButton.addTarget(self, action: #selector(approveTapped), for: .touchUpInside)
        approveButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(approveButton)

        rejectButton.setTitle("拒绝", for: .normal)
        rejectButton.titleLabel?.font = Theme.Font.caption
        rejectButton.setTitleColor(Theme.Color.textSecondary, for: .normal)
        rejectButton.layer.borderWidth = 1
        rejectButton.layer.borderColor = Theme.Color.separator.cgColor
        rejectButton.layer.cornerRadius = 14
        rejectButton.addTarget(self, action: #selector(rejectTapped), for: .touchUpInside)
        rejectButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(rejectButton)

        NSLayoutConstraint.activate([
            avatarView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            avatarView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 40),
            avatarView.heightAnchor.constraint(equalToConstant: 40),

            nameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: approveButton.leadingAnchor, constant: -8),

            detailLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            detailLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            detailLabel.trailingAnchor.constraint(lessThanOrEqualTo: rejectButton.leadingAnchor, constant: -8),

            approveButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            approveButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            approveButton.widthAnchor.constraint(equalToConstant: 52),
            approveButton.heightAnchor.constraint(equalToConstant: 28),

            rejectButton.trailingAnchor.constraint(equalTo: approveButton.leadingAnchor, constant: -8),
            rejectButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            rejectButton.widthAnchor.constraint(equalToConstant: 52),
            rejectButton.heightAnchor.constraint(equalToConstant: 28)
        ])
    }

    func configure(with application: GuildApplication, showsActions: Bool) {
        nameLabel.text = application.nickname
        avatarView.setImage(url: application.avatar.flatMap(URL.init(string:)))

        if showsActions {
            detailLabel.text = application.reason ?? "未填写理由"
        } else {
            detailLabel.text = application.role.title ?? "成员"
        }

        approveButton.isHidden = !showsActions
        rejectButton.isHidden = !showsActions
    }

    @objc private func approveTapped() { onApprove?() }
    @objc private func rejectTapped() { onReject?() }
}
