import UIKit

/// 公会列表。
///
/// 对应 Android `FamilyListActivity` / `FamilyActivity`(family-lib,18 个 Activity)。
/// iOS 侧先只做「看 + 申请加入」,创建 / 转让 / 审批排在后面。
final class GuildListViewController: BaseViewController {

    private let searchBar = UISearchBar()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var guilds: [Guild] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "公会"

        // 两个入口:创建、查看我的申请。
        // 分开是因为「已提交等审核」的用户点「创建」只会被拒,
        // 他真正需要的是看进度。
        let createItem = UIBarButtonItem(title: "创建", style: .plain,
                                         target: self, action: #selector(createTapped))
        let applyItem = UIBarButtonItem(title: "我的申请", style: .plain,
                                        target: self, action: #selector(applyTapped))
        navigationItem.rightBarButtonItems = [createItem, applyItem]

        setupUI()
        Task { await load() }
    }

    @objc private func applyTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        navigationController?.pushViewController(GuildApplyStatusViewController(), animated: true)
    }

    @objc private func createTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        navigationController?.pushViewController(GuildCreateViewController(), animated: true)
    }

    private func setupUI() {
        searchBar.placeholder = "搜索公会名称"
        searchBar.searchBarStyle = .minimal
        searchBar.delegate = self
        searchBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(searchBar)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 88
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(GuildCell.self, forCellReuseIdentifier: GuildCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "还没有公会"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            searchBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),

            tableView.topAnchor.constraint(equalTo: searchBar.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        Task { await load() }
    }

    private func load(keyword: String? = nil) async {
        do {
            let items = try await GuildService.fetchList(keyword: keyword)
            await MainActor.run {
                guilds = items
                refreshControl.endRefreshing()
                tableView.reloadData()
                emptyLabel.isHidden = !items.isEmpty
            }
        } catch {
            await MainActor.run {
                refreshControl.endRefreshing()
                emptyLabel.isHidden = !guilds.isEmpty
                showError(error)
            }
        }
    }
}

// MARK: - 列表

extension GuildListViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        guilds.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: GuildCell.reuseID, for: indexPath)
        if let cell = cell as? GuildCell {
            cell.configure(with: guilds[indexPath.row])
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let detail = GuildDetailViewController(guild: guilds[indexPath.row])
        navigationController?.pushViewController(detail, animated: true)
    }
}

// MARK: - 搜索

extension GuildListViewController: UISearchBarDelegate {

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
        Task { await load(keyword: searchBar.text) }
    }

    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        searchBar.text = nil
        searchBar.resignFirstResponder()
        Task { await load() }
    }
}

// MARK: - 单元格

private final class GuildCell: UITableViewCell {

    static let reuseID = "GuildCell"

    private let logoView = UIImageView()
    private let nameLabel = UILabel()
    private let metaLabel = UILabel()
    private let hintLabel = UILabel()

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
        contentView.layer.cornerRadius = Theme.Metric.cornerLarge

        logoView.contentMode = .scaleAspectFill
        logoView.clipsToBounds = true
        logoView.layer.cornerRadius = 26
        logoView.backgroundColor = Theme.Color.surfaceElevated
        logoView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(logoView)

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        metaLabel.font = Theme.Font.caption
        metaLabel.textColor = Theme.Color.textTertiary
        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(metaLabel)

        hintLabel.font = Theme.Font.caption
        hintLabel.textColor = Theme.Color.brand
        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(hintLabel)

        NSLayoutConstraint.activate([
            logoView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            logoView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            logoView.widthAnchor.constraint(equalToConstant: 52),
            logoView.heightAnchor.constraint(equalToConstant: 52),

            nameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            nameLabel.leadingAnchor.constraint(equalTo: logoView.trailingAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),

            metaLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 6),
            metaLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),

            hintLabel.topAnchor.constraint(equalTo: metaLabel.bottomAnchor, constant: 4),
            hintLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor)
        ])

        contentView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12).isActive = true
        contentView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12).isActive = true
        contentView.topAnchor.constraint(equalTo: topAnchor, constant: 5).isActive = true
        contentView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5).isActive = true
    }

    func configure(with guild: Guild) {
        nameLabel.text = guild.name
        metaLabel.text = "\(guild.memberCount) 成员 · \(guild.anchorCount) 主播 · 抽成 \(Int(guild.incomeRatio))%"
        hintLabel.text = guild.isJoined ? guild.joinHint : "\(guild.settlementText) · \(guild.joinHint)"
        logoView.setImage(url: guild.avatar.flatMap(URL.init(string:)))
    }
}

// MARK: - 公会详情

/// 公会详情。
///
/// 展示基本信息、结算方式、抽成比例,并提供「申请加入」。
///
/// **抽成比例是明确展示的** —— 主播入会前必须知道自己能拿多少。
/// Android 端把比例藏在后台配置里,主播只能从「到账比预期少」反推,这是个信任问题。
final class GuildDetailViewController: BaseViewController {

    private let guild: Guild
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()

    init(guild: Guild) {
        self.guild = guild
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = guild.name
        setupUI()
    }

    private func setupUI() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16)
        ])

        contentStack.addArrangedSubview(makeInfoCard())
        contentStack.addArrangedSubview(makeIncomeCard())

        // 会长 / 管理才显示管理入口。真正的权限仍由后端校验,
        // 客户端只是不给普通成员一个点了会被拒的按钮。
        if guild.canManage {
            let manageButton = UIButton(type: .system)
            manageButton.setTitle("公会管理", for: .normal)
            manageButton.titleLabel?.font = Theme.Font.title
            manageButton.setTitleColor(Theme.Color.textPrimary, for: .normal)
            manageButton.backgroundColor = Theme.Color.surface
            manageButton.layer.cornerRadius = 24
            manageButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
            manageButton.addTarget(self, action: #selector(openManage), for: .touchUpInside)
            contentStack.addArrangedSubview(manageButton)
        }

        if guild.isJoined {
            contentStack.addArrangedSubview(makeActionButton(
                title: "公会房间", action: #selector(openRooms)
            ))
            contentStack.addArrangedSubview(makeActionButton(
                title: "公会流水", action: #selector(openRoomsIncome)
            ))
        }

        if !guild.isJoined {
            let joinButton = UIButton(type: .system)
            joinButton.setTitle("申请加入", for: .normal)
            joinButton.titleLabel?.font = Theme.Font.title
            joinButton.setTitleColor(.white, for: .normal)
            joinButton.backgroundColor = Theme.Color.brand
            joinButton.layer.cornerRadius = 24
            joinButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
            joinButton.addTarget(self, action: #selector(applyJoin), for: .touchUpInside)
            contentStack.addArrangedSubview(joinButton)
        }

        let hint = UILabel()
        hint.font = Theme.Font.caption
        hint.numberOfLines = 0
        hint.textColor = Theme.Color.textTertiary
        hint.text = "加入公会后开播需要公会审核通过;分成比例以公会实际配置为准。"
        contentStack.addArrangedSubview(hint)
    }

    private func makeInfoCard() -> UIView {
        let card = UIView()
        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerLarge

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16)
        ])

        stack.addArrangedSubview(makeLine("会长", guild.linkman ?? "—"))
        stack.addArrangedSubview(makeLine("成员", "\(guild.memberCount) 人"))
        stack.addArrangedSubview(makeLine("主播", "\(guild.anchorCount) 人"))
        stack.addArrangedSubview(makeLine("房间", "\(guild.roomCount) 个"))
        stack.addArrangedSubview(makeLine("结算", guild.settlementText))

        if let intro = guild.intro, !intro.isEmpty {
            let label = UILabel()
            label.font = Theme.Font.footnote
            label.textColor = Theme.Color.textSecondary
            label.numberOfLines = 0
            label.text = intro
            stack.addArrangedSubview(label)
        }

        return card
    }

    private func makeIncomeCard() -> UIView {
        let card = UIView()
        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerLarge

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16)
        ])

        stack.addArrangedSubview(makeLine("公会抽成", "\(Int(guild.incomeRatio))%"))
        stack.addArrangedSubview(makeLine("本周流水", ProfileSnapshot.formatBalance(guild.weekIncome)))
        stack.addArrangedSubview(makeLine("本月流水", ProfileSnapshot.formatBalance(guild.monthIncome)))

        // 用「1000 金币礼物」做一次预估,让主播直观看到分成后到手多少。
        // 比例来自公会配置,主播分成比例则取配置兜底值。
        let preview = GuildIncomeCalculator.split(
            amount: 1000,
            hasGuild: true,
            ratios: IncomeRatios.parse(JSONObject([:])),
            guildRatio: guild.incomeRatio
        )
        stack.addArrangedSubview(makeLine("1000 金币礼物主播约得", "\(Int(preview.anchor))"))

        return card
    }

    private func makeLine(_ title: String, _ value: String) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = Theme.Font.footnote
        titleLabel.textColor = Theme.Color.textTertiary

        let valueLabel = UILabel()
        valueLabel.text = value
        valueLabel.font = Theme.Font.footnote
        valueLabel.textColor = Theme.Color.textPrimary
        valueLabel.textAlignment = .right
        valueLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        row.addArrangedSubview(titleLabel)
        row.addArrangedSubview(valueLabel)
        return row
    }

    private func makeActionButton(title: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.title
        button.setTitleColor(Theme.Color.textPrimary, for: .normal)
        button.backgroundColor = Theme.Color.surface
        button.layer.cornerRadius = 24
        button.heightAnchor.constraint(equalToConstant: 48).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    @objc private func openManage() {
        navigationController?.pushViewController(
            GuildManageViewController(unionId: guild.id),
            animated: true
        )
    }

    @objc private func openRooms() {
        let controller = GuildRoomsViewController(unionId: guild.id)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func openRoomsIncome() {
        let controller = GuildIncomeRecordsViewController(unionId: guild.id)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func applyJoin() {
        showLoading("提交中")
        Task {
            do {
                try await GuildService.applyJoin(unionId: guild.id)
                await MainActor.run {
                    hideLoading()
                    showToast("申请已提交,等待公会审核")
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
