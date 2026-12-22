import UIKit

/// 反馈记录(对应 Android `FeedbackRecordActivity`)。
///
/// 列表接口用后端实际可用的 `feedback/queryFeedbackList`(分页信封 `rows/total`),
/// 支持下拉刷新与上拉加载更多。
final class FeedbackRecordViewController: BaseViewController {

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var items: [FeedbackRecord] = []
    private var page = 1
    private let pageSize = 10
    private var hasMore = true
    private var isLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "反馈记录"
        setupUI()
        Task { await loadPage(1, replace: true) }
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 160
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(FeedbackRecordCell.self, forCellReuseIdentifier: FeedbackRecordCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "暂无反馈记录"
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
            let result = try await SupportService.fetchFeedbackRecords(page: targetPage, pageSize: pageSize)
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
            emptyLabel.text = AuthManager.shared.isLoggedIn ? "暂无反馈记录" : "登录后查看反馈记录"
            emptyLabel.isHidden = false
        } else {
            emptyLabel.isHidden = true
        }
    }
}

// MARK: - 列表

extension FeedbackRecordViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: FeedbackRecordCell.reuseID,
                                                 for: indexPath)
        guard let cell = cell as? FeedbackRecordCell, items.indices.contains(indexPath.row) else {
            return cell
        }
        cell.configure(with: items[indexPath.row])
        return cell
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        loadMoreIfNeeded(at: indexPath)
    }
}

// MARK: - 单元格

private final class FeedbackRecordCell: UITableViewCell {

    static let reuseID = "FeedbackRecordCell"

    private let card = UIView()
    private let contentStack = UIStackView()
    private let contentLabel = UILabel()
    private let imagesRow = UIStackView()
    private let typeLabel = UILabel()
    private let contactLabel = UILabel()
    private let timeLabel = UILabel()
    private let replyContainer = UIView()
    private let replyLabel = UILabel()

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

        contentStack.axis = .vertical
        contentStack.spacing = 8
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(contentStack)

        contentLabel.font = Theme.Font.body
        contentLabel.textColor = Theme.Color.textPrimary
        contentLabel.numberOfLines = 0
        contentStack.addArrangedSubview(contentLabel)

        imagesRow.axis = .horizontal
        imagesRow.spacing = 6
        imagesRow.alignment = .center
        contentStack.addArrangedSubview(imagesRow)

        configureMetaLabel(typeLabel)
        configureMetaLabel(contactLabel)
        configureMetaLabel(timeLabel)
        contentStack.addArrangedSubview(typeLabel)
        contentStack.addArrangedSubview(contactLabel)
        contentStack.addArrangedSubview(timeLabel)

        replyContainer.backgroundColor = Theme.Color.surfaceElevated
        replyContainer.layer.cornerRadius = 8
        replyLabel.font = Theme.Font.footnote
        replyLabel.textColor = Theme.Color.textPrimary
        replyLabel.numberOfLines = 0
        replyLabel.translatesAutoresizingMaskIntoConstraints = false
        replyContainer.addSubview(replyLabel)
        contentStack.addArrangedSubview(replyContainer)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            contentStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
            contentStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            contentStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),

            replyLabel.topAnchor.constraint(equalTo: replyContainer.topAnchor, constant: 8),
            replyLabel.bottomAnchor.constraint(equalTo: replyContainer.bottomAnchor, constant: -8),
            replyLabel.leadingAnchor.constraint(equalTo: replyContainer.leadingAnchor, constant: 10),
            replyLabel.trailingAnchor.constraint(equalTo: replyContainer.trailingAnchor, constant: -10)
        ])
    }

    private func configureMetaLabel(_ label: UILabel) {
        label.font = Theme.Font.caption
        label.textColor = Theme.Color.textTertiary
        label.numberOfLines = 0
    }

    func configure(with record: FeedbackRecord) {
        contentLabel.text = record.content

        typeLabel.text = "反馈类型：\(record.typeName)"
        typeLabel.isHidden = record.typeName.isEmpty

        contactLabel.text = "联系方式：\(record.contactWay)"
        contactLabel.isHidden = record.contactWay.isEmpty

        timeLabel.text = "反馈时间：\(record.createTime)"
        timeLabel.isHidden = record.createTime.isEmpty

        replyContainer.isHidden = !record.hasReply
        if record.hasReply {
            let reply = record.handleContent.isEmpty ? "已处理" : record.handleContent
            replyLabel.text = "平台回复：\(reply)"
        }

        imagesRow.arrangedSubviews.forEach { $0.removeFromSuperview() }
        imagesRow.isHidden = record.imageURLs.isEmpty
        guard !record.imageURLs.isEmpty else { return }

        for path in record.imageURLs.prefix(3) {
            let imageView = UIImageView()
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            imageView.layer.cornerRadius = 8
            imageView.backgroundColor = Theme.Color.surfaceElevated
            imageView.setImage(url: SupportImageURL.resolve(path))
            imageView.widthAnchor.constraint(equalToConstant: 64).isActive = true
            imageView.heightAnchor.constraint(equalToConstant: 64).isActive = true
            imagesRow.addArrangedSubview(imageView)
        }

        if record.imageURLs.count > 3 {
            let moreLabel = UILabel()
            moreLabel.text = "+\(record.imageURLs.count - 3)"
            moreLabel.font = Theme.Font.footnote
            moreLabel.textColor = Theme.Color.textSecondary
            imagesRow.addArrangedSubview(moreLabel)
        }
    }
}
