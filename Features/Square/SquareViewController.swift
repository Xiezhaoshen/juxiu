import UIKit

/// 广场:动态信息流。
///
/// 对应 Android `DynamicFragment` + `RecommendDynamicFragment`。
/// 接口 `dynamic/dynamic/list`,`pageNum` / `pageSize` 分页。
///
/// P4 阶段只做「看」:列表、图片九宫格、点赞数、时间。
/// 发布 / 评论 / 点赞交互排在后面(点赞需要 `dynamic/dynamicPraise/add`)。
final class SquareViewController: BaseViewController {

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var posts: [DynamicPost] = []
    private var pageNum = 1
    private let pageSize = 20
    private var isLoading = false
    private var hasMore = true

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "广场"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "发布", style: .plain, target: self, action: #selector(composeTapped)
        )
        setupUI()
        Task { await reload() }
    }

    @objc private func composeTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }

        let compose = DynamicComposeViewController()
        compose.onPublished = { [weak self] in
            // 发布成功后刷新列表,让新动态立刻出现在顶部
            Task { await self?.reload() }
        }
        navigationController?.pushViewController(compose, animated: true)
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 220
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(DynamicPostCell.self, forCellReuseIdentifier: DynamicPostCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "还没有动态"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        Task { await reload() }
    }

    private func reload() async {
        pageNum = 1
        hasMore = true
        await load(reset: true)
    }

    private func loadMore() async {
        guard hasMore else { return }
        pageNum += 1
        await load(reset: false)
    }

    private func load(reset: Bool) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            let page = try await APIClient.shared.request(
                Endpoint(
                    path: API.Dynamic.list, method: .get,
                    parameters: Endpoint.params(
                        ("pageNum", reset ? 1 : pageNum),
                        ("pageSize", pageSize)
                    )
                ),
                as: PageResult<JSONObject>.self
            )

            let items = page.items.map(DynamicPost.init)
            hasMore = items.count >= pageSize

            await MainActor.run {
                if reset {
                    posts = items
                } else {
                    // 去重:分页期间有新动态插入会导致同一条出现两次
                    let existing = Set(posts.map(\.id))
                    posts.append(contentsOf: items.filter { !existing.contains($0.id) })
                }
                tableView.reloadData()
                refreshControl.endRefreshing()
                updateEmptyState()
            }
        } catch {
            await MainActor.run {
                if !reset { pageNum = max(1, pageNum - 1) }
                refreshControl.endRefreshing()
                updateEmptyState()
                showError(error)
            }
        }
    }

    /// 空态文案。
    ///
    /// `dynamic/dynamic/list` 需要登录：未登录时返回 code 2，列表必然为空。
    /// 原来一律显示「还没有动态」，会让人以为社区没内容，实际只是没登录。
    private func updateEmptyState() {
        if posts.isEmpty {
            emptyLabel.text = AuthManager.shared.isLoggedIn ? "还没有动态" : "登录后查看动态"
            emptyLabel.isHidden = false
        } else {
            emptyLabel.isHidden = true
        }
    }
}

// MARK: - 列表

extension SquareViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        posts.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: DynamicPostCell.reuseID, for: indexPath)
        if let cell = cell as? DynamicPostCell {
            cell.configure(with: posts[indexPath.row])
        }
        return cell
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        guard indexPath.row >= posts.count - 3 else { return }
        Task { await loadMore() }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard posts.indices.contains(indexPath.row) else { return }

        let detail = DynamicDetailViewController(post: posts[indexPath.row])
        navigationController?.pushViewController(detail, animated: true)
    }
}

// MARK: - 单元格

private final class DynamicPostCell: UITableViewCell {

    static let reuseID = "DynamicPostCell"

    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let timeLabel = UILabel()
    private let contentLabel = UILabel()
    private let imagesStack = UIStackView()
    private let metaLabel = UILabel()
    /// 图片区高度。无图时改成 0,而不是再叠一条约束 ——
    /// 两条同轴约束会冲突,轻则布局乱,重则控制台刷警告。
    private var imagesHeightConstraint: NSLayoutConstraint?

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
        contentView.clipsToBounds = true

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 18
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(avatarView)

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(timeLabel)

        contentLabel.font = Theme.Font.body
        contentLabel.textColor = Theme.Color.textPrimary
        contentLabel.numberOfLines = 0
        contentLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(contentLabel)

        imagesStack.axis = .horizontal
        imagesStack.spacing = 4
        imagesStack.distribution = .fillEqually
        imagesStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(imagesStack)

        metaLabel.font = Theme.Font.caption
        metaLabel.textColor = Theme.Color.textTertiary
        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(metaLabel)

        NSLayoutConstraint.activate([
            avatarView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            avatarView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            avatarView.widthAnchor.constraint(equalToConstant: 36),
            avatarView.heightAnchor.constraint(equalToConstant: 36),

            nameLabel.topAnchor.constraint(equalTo: avatarView.topAnchor, constant: 1),
            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -14),

            timeLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),
            timeLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),

            contentLabel.topAnchor.constraint(equalTo: avatarView.bottomAnchor, constant: 10),
            contentLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            contentLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),

            imagesStack.topAnchor.constraint(equalTo: contentLabel.bottomAnchor, constant: 8),
            imagesStack.leadingAnchor.constraint(equalTo: contentLabel.leadingAnchor),
            imagesStack.trailingAnchor.constraint(equalTo: contentLabel.trailingAnchor),

            metaLabel.topAnchor.constraint(equalTo: imagesStack.bottomAnchor, constant: 10),
            metaLabel.leadingAnchor.constraint(equalTo: contentLabel.leadingAnchor),
            metaLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -14)
        ])

        let height = imagesStack.heightAnchor.constraint(equalToConstant: 96)
        height.isActive = true
        imagesHeightConstraint = height

        contentView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12).isActive = true
        contentView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12).isActive = true
        contentView.topAnchor.constraint(equalTo: topAnchor, constant: 5).isActive = true
        contentView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5).isActive = true
    }

    func configure(with post: DynamicPost) {
        nameLabel.text = post.nickname
        timeLabel.text = post.relativeTime
        contentLabel.text = post.content
        avatarView.setImage(url: post.avatar.flatMap(URL.init(string:)))

        metaLabel.text = "\(post.likeCount) 赞 · \(post.commentCount) 评论"

        // 最多展示 3 张,超出用「+N」占位 —— 一行高度有限,铺满反而看不清
        imagesStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let images = Array(post.images.prefix(3))
        imagesStack.isHidden = images.isEmpty
        imagesHeightConstraint?.constant = images.isEmpty ? 0 : 96

        for urlString in images {
            let view = UIImageView()
            view.contentMode = .scaleAspectFill
            view.clipsToBounds = true
            view.layer.cornerRadius = Theme.Metric.cornerSmall
            view.backgroundColor = Theme.Color.surfaceElevated
            view.setImage(url: URL(string: urlString))
            imagesStack.addArrangedSubview(view)
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imagesStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        imagesStack.isHidden = false
        imagesHeightConstraint?.constant = 96
    }
}
