import UIKit

/// 帮助中心列表基类。
///
/// 两个 Android 页面共用同一份后端数据:
/// - `HelpActivity`(设置里的「帮助与反馈」)→ 列表 + 底部「意见反馈」按钮
/// - `CommonProblemActivity`(我的里的「常见问题」)→ 纯列表
///
/// 两者点进去都进入 `HelpDetailViewController`,但 Android 的
/// `HelpActivity` 在详情页底部还有「意见反馈」,`CommonProblemActivity` 没有。
class SupportHelpListViewController: BaseViewController {

    private let pageTitle: String
    private let showsFeedbackEntry: Bool

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()
    private let feedbackButton = UIButton(type: .system)

    private var items: [SupportHelpItem] = []

    init(pageTitle: String, showsFeedbackEntry: Bool) {
        self.pageTitle = pageTitle
        self.showsFeedbackEntry = showsFeedbackEntry
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = pageTitle
        setupUI()
        Task { await load() }
    }

    // MARK: - 构建

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 56
        tableView.dataSource = self
        tableView.delegate = self
        tableView.tableFooterView = UIView()
        tableView.register(SupportHelpCell.self, forCellReuseIdentifier: SupportHelpCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "暂无帮助内容"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        var tableBottomAnchor = view.bottomAnchor

        if showsFeedbackEntry {
            feedbackButton.setTitle("意见反馈", for: .normal)
            feedbackButton.titleLabel?.font = Theme.Font.title
            feedbackButton.setTitleColor(Theme.Color.brand, for: .normal)
            feedbackButton.setTitleColor(Theme.Color.brandPressed, for: .highlighted)
            feedbackButton.backgroundColor = .clear
            feedbackButton.layer.cornerRadius = 22
            feedbackButton.layer.borderWidth = 1
            feedbackButton.layer.borderColor = Theme.Color.brand.cgColor
            feedbackButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
            feedbackButton.addTarget(self, action: #selector(openFeedback), for: .touchUpInside)
            feedbackButton.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(feedbackButton)

            NSLayoutConstraint.activate([
                feedbackButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
                feedbackButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
                feedbackButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24)
            ])
            tableBottomAnchor = feedbackButton.topAnchor
        }

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: tableBottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        Task { await load() }
    }

    private func load() async {
        guard AuthManager.shared.isLoggedIn else {
            await MainActor.run {
                refreshControl.endRefreshing()
                items = []
                tableView.reloadData()
                emptyLabel.text = "登录后查看帮助"
                emptyLabel.isHidden = false
            }
            return
        }

        do {
            let list = try await SupportService.fetchHelpList()
            await MainActor.run {
                items = list
                refreshControl.endRefreshing()
                tableView.reloadData()
                updateEmptyState()
            }
        } catch {
            await MainActor.run {
                refreshControl.endRefreshing()
                updateEmptyState()
                showError(error)
            }
        }
    }

    private func updateEmptyState() {
        emptyLabel.text = "暂无帮助内容"
        emptyLabel.isHidden = !items.isEmpty
    }

    @objc private func openFeedback() {
        navigationController?.pushViewController(FeedbackViewController(), animated: true)
    }
}

// MARK: - 列表

extension SupportHelpListViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: SupportHelpCell.reuseID, for: indexPath)
        guard let cell = cell as? SupportHelpCell, items.indices.contains(indexPath.row) else {
            return cell
        }
        cell.configure(with: items[indexPath.row])
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard items.indices.contains(indexPath.row) else { return }
        let item = items[indexPath.row]
        let controller = HelpDetailViewController(
            title: item.title,
            content: item.content,
            showsFeedbackEntry: showsFeedbackEntry
        )
        navigationController?.pushViewController(controller, animated: true)
    }
}

// MARK: - 入口

/// 设置 → 帮助与反馈(对应 Android `HelpActivity`)。
final class HelpViewController: SupportHelpListViewController {

    init() {
        super.init(pageTitle: "帮助与反馈", showsFeedbackEntry: true)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// 我的 → 常见问题(对应 Android `CommonProblemActivity`)。
final class CommonProblemViewController: SupportHelpListViewController {

    init() {
        super.init(pageTitle: "常见问题", showsFeedbackEntry: false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

// MARK: - 单元格

private final class SupportHelpCell: UITableViewCell {

    static let reuseID = "SupportHelpCell"

    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))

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

        iconView.contentMode = .scaleAspectFit
        iconView.tintColor = Theme.Color.brand
        iconView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(iconView)

        titleLabel.font = Theme.Font.body
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        chevron.tintColor = Theme.Color.textTertiary
        chevron.contentMode = .scaleAspectFit
        chevron.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(chevron)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            iconView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 20),
            iconView.heightAnchor.constraint(equalToConstant: 20),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            titleLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -8),

            chevron.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            chevron.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 12),
            chevron.heightAnchor.constraint(equalToConstant: 18)
        ])
    }

    func configure(with item: SupportHelpItem) {
        titleLabel.text = item.title
        let placeholder = UIImage(systemName: "questionmark.circle.fill")
        iconView.setImage(url: SupportImageURL.resolve(item.image), placeholder: placeholder)
    }
}
