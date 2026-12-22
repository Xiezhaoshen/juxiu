import UIKit

/// 系统消息 / 公会消息列表。
///
/// 对应安卓 `SystemMessageActivity.start(ctx, 6)`:独立页面,自己请求
/// `message/systemList?msgType=6`。默认构造即公会消息,传 0 可复用给系统消息。
/// 与已有 `MessageViewController` 的系统 Tab 不同,这里支持后端分页,
/// 并保留公会消息的「同意 / 拒绝」操作(后端真实存在三条审批接口)。
final class SystemMessageListViewController: BaseViewController {

    private let msgType: Int
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var items: [GuildMessageItem] = []
    private var page = 1
    private var hasMore = true
    private var isLoading = false
    private var actionInFlight = false

    /// 默认打开公会消息,与安卓 `MessageFragment` 的「公会」入口一致。
    init(msgType: Int = GuildMessageItem.guildMsgType) {
        self.msgType = msgType
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = msgType == GuildMessageItem.guildMsgType ? "公会消息" : "系统消息"
        setupUI()
        Task { await loadPage(1, replace: true) }
    }

    private func setupUI() {
        let background = Theme.androidBackground()
        background.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(background)
        NSLayoutConstraint.activate([
            background.topAnchor.constraint(equalTo: view.topAnchor),
            background.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            background.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            background.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 160
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(SystemMessageCell.self, forCellReuseIdentifier: SystemMessageCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        guard !isLoading else {
            refreshControl.endRefreshing()
            return
        }
        Task { await loadPage(1, replace: true) }
    }

    private func loadMoreIfNeeded(at indexPath: IndexPath) {
        guard hasMore, !isLoading, indexPath.row >= items.count - 3 else { return }
        Task { await loadPage(page + 1, replace: false) }
    }

    private func loadPage(_ targetPage: Int, replace: Bool) async {
        guard !isLoading else { return }

        guard AuthManager.shared.isLoggedIn else {
            await MainActor.run {
                if replace { items = [] }
                refreshControl.endRefreshing()
                updateEmptyState()
            }
            return
        }

        isLoading = true
        do {
            let result = try await GuildMessageService.fetchPage(msgType: msgType, page: targetPage)
            await MainActor.run {
                isLoading = false
                if replace {
                    items = result.items
                } else {
                    items.append(contentsOf: result.items)
                }
                page = targetPage
                hasMore = result.total > items.count && !result.items.isEmpty
                refreshControl.endRefreshing()
                tableView.reloadData()
                updateEmptyState()
            }
        } catch {
            await MainActor.run {
                isLoading = false
                refreshControl.endRefreshing()
                updateEmptyState()
                showError(error)
            }
        }
    }

    private func updateEmptyState() {
        if items.isEmpty {
            emptyLabel.text = AuthManager.shared.isLoggedIn
                ? (msgType == GuildMessageItem.guildMsgType ? "暂无公会消息" : "暂无系统消息")
                : "登录后查看消息"
            emptyLabel.isHidden = false
        } else {
            emptyLabel.isHidden = true
        }
    }

    // MARK: - 审批

    private func confirmAction(for item: GuildMessageItem, approval: GuildApproval) {
        guard let prompt = item.actionPrompt else { return }
        let alert = UIAlertController(title: "提示", message: prompt, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(
            title: "确定",
            style: approval == .reject ? .destructive : .default
        ) { [weak self] _ in
            self?.performAction(for: item, approval: approval)
        })
        present(alert, animated: true)
    }

    private func performAction(for item: GuildMessageItem, approval: GuildApproval) {
        guard !actionInFlight else { return }
        actionInFlight = true
        showLoading("处理中")

        Task {
            do {
                try await GuildMessageService.respond(to: item, approval: approval)
                await MainActor.run {
                    actionInFlight = false
                    hideLoading()
                    showToast(approval == .approve ? "已同意" : "已拒绝")
                    Task { await loadPage(1, replace: true) }
                }
            } catch {
                await MainActor.run {
                    actionInFlight = false
                    hideLoading()
                    showError(error)
                }
            }
        }
    }
}

// MARK: - 列表

extension SystemMessageListViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(
            withIdentifier: SystemMessageCell.reuseID,
            for: indexPath
        )
        guard let cell = cell as? SystemMessageCell,
              items.indices.contains(indexPath.row) else {
            return cell
        }

        let item = items[indexPath.row]
        cell.configure(with: item)
        cell.onApprove = { [weak self] in
            self?.confirmAction(for: item, approval: .approve)
        }
        cell.onReject = { [weak self] in
            self?.confirmAction(for: item, approval: .reject)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard items.indices.contains(indexPath.row) else { return }
        let item = items[indexPath.row]

        // 安卓 `SystemMessageActivity`:skipType==1 的公会消息留在列表处理审批,
        // 其余消息(系统通知、动态通知等)打开本地详情页。
        guard item.skipType != 1 else { return }
        let detail = SystemMessageDetailViewController(item: item)
        navigationController?.pushViewController(detail, animated: true)
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        loadMoreIfNeeded(at: indexPath)
    }
}

// MARK: - 单元格

private final class SystemMessageCell: UITableViewCell {

    static let reuseID = "SystemMessageCell"

    var onApprove: (() -> Void)?
    var onReject: (() -> Void)?

    private let card = UIView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let coverView = UIImageView()
    private let timeLabel = UILabel()
    private let actionRow = UIStackView()
    private let stateLabel = UILabel()
    private let rejectButton = UIButton(type: .system)
    private let approveButton = UIButton(type: .system)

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

        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerLarge
        card.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(card)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        titleLabel.font = Theme.Font.title
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.numberOfLines = 2
        stack.addArrangedSubview(titleLabel)

        subtitleLabel.font = Theme.Font.body
        subtitleLabel.textColor = Theme.Color.textSecondary
        subtitleLabel.numberOfLines = 2
        stack.addArrangedSubview(subtitleLabel)

        coverView.contentMode = .scaleAspectFill
        coverView.clipsToBounds = true
        coverView.layer.cornerRadius = 8
        coverView.backgroundColor = Theme.Color.surfaceElevated
        // 隐藏的 arrangedSubview 会被 StackView 压成 0,高度约束不能是 required,
        // 否则运行时会出现约束冲突。
        let coverHeight = coverView.heightAnchor.constraint(equalToConstant: 150)
        coverHeight.priority = .defaultHigh
        coverHeight.isActive = true
        stack.addArrangedSubview(coverView)

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary
        stack.addArrangedSubview(timeLabel)

        actionRow.axis = .horizontal
        actionRow.alignment = .center
        actionRow.spacing = 10

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        actionRow.addArrangedSubview(spacer)
        actionRow.addArrangedSubview(stateLabel)
        actionRow.addArrangedSubview(rejectButton)
        actionRow.addArrangedSubview(approveButton)
        stack.addArrangedSubview(actionRow)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14)
        ])

        stateLabel.font = Theme.Font.caption
        stateLabel.textColor = Theme.Color.brand
        stateLabel.textAlignment = .center

        configureButton(rejectButton, title: "拒绝", filled: false)
        rejectButton.addTarget(self, action: #selector(rejectTapped), for: .touchUpInside)
        configureButton(approveButton, title: "同意", filled: true)
        approveButton.addTarget(self, action: #selector(approveTapped), for: .touchUpInside)
    }

    private func configureButton(_ button: UIButton, title: String, filled: Bool) {
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.footnote
        button.setTitleColor(filled ? .white : Theme.Color.brand, for: .normal)
        button.backgroundColor = filled ? Theme.Color.brand : .clear
        button.layer.cornerRadius = 14
        button.layer.borderWidth = filled ? 0 : 1
        button.layer.borderColor = Theme.Color.brand.cgColor
        let width = button.widthAnchor.constraint(equalToConstant: 69)
        width.priority = .defaultHigh
        width.isActive = true
        let height = button.heightAnchor.constraint(equalToConstant: 28)
        height.priority = .defaultHigh
        height.isActive = true
    }

    @objc private func approveTapped() {
        onApprove?()
    }

    @objc private func rejectTapped() {
        onReject?()
    }

    func configure(with item: GuildMessageItem) {
        titleLabel.text = item.title
        subtitleLabel.text = item.subtitle
        subtitleLabel.isHidden = item.subtitle.isEmpty

        coverView.setImage(url: item.imageURL)
        coverView.isHidden = item.imageURL == nil

        timeLabel.text = item.time
        timeLabel.isHidden = item.time.isEmpty

        let actionable = item.isActionable
        let status = item.statusText
        approveButton.isHidden = !actionable
        rejectButton.isHidden = !actionable
        stateLabel.text = status
        stateLabel.isHidden = status == nil
        actionRow.isHidden = !actionable && status == nil
    }
}
