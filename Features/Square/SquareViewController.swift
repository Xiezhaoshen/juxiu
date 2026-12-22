import UIKit

/// 广场:动态信息流。
///
/// 对应 Android `DynamicFragment` + `RecommendDynamicFragment`。
/// 接口 `dynamic/dynamic/list`,`pageNum` / `pageSize` 分页。
///
/// P4 阶段只做「看」:列表、图片九宫格、点赞数、时间。
/// 发布 / 评论 / 点赞交互排在后面(点赞需要 `dynamic/dynamicPraise/add`)。
final class SquareViewController: BaseViewController {

    /// 只展示某个用户的动态(为空表示广场全部);设置后隐藏顶部 tab 栏。
    private let userIdFilter: String
    private let showsFeedTabs: Bool
    private let showsCompose: Bool
    private var busyIds: Set<String> = []

    init(userId: String = "", showsFeedTabs: Bool = true, showsCompose: Bool = true) {
        self.userIdFilter = userId
        self.showsFeedTabs = showsFeedTabs
        self.showsCompose = showsCompose
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()
    private let topBar = UIView()
    private let squareTabs = UIStackView()
    private var selectedTab = 1

    private var posts: [DynamicPost] = []
    private var pageNum = 1
    private let pageSize = 20
    private var isLoading = false
    private var hasMore = true

    override func viewDidLoad() {
        super.viewDidLoad()
        if !showsFeedTabs {
            title = userIdFilter.isEmpty ? "我的动态" : "TA 的动态"
            if showsCompose {
                navigationItem.rightBarButtonItem = UIBarButtonItem(
                    barButtonSystemItem: .add, target: self, action: #selector(composeTapped)
                )
            }
        }
        setupUI()
        setupTopBar()
        Task { await reload() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 安卓广场没有系统导航栏,顶部由 关注/全部/最新 + 右侧按钮占据
        navigationController?.setNavigationBarHidden(showsFeedTabs, animated: animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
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
        let background = Theme.androidBackground()
        background.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(background)

        // topBar 必须先进入视图层级:下面 tableView 的约束引用了它,
        // 若此时它还没被 addSubview,激活约束会抛
        // 「Unable to activate constraint ... no common ancestor」并崩溃。
        topBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBar)
        if !showsFeedTabs { topBar.isHidden = true }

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
            tableView.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),

            background.topAnchor.constraint(equalTo: view.topAnchor),
            background.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            background.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            background.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    /// 顶栏:左侧 关注/全部/最新,右侧搜索与发布。
    private func setupTopBar() {
        // topBar 已在 setupUI 里挂好,这里只填内容
        squareTabs.axis = .horizontal
        squareTabs.spacing = 22
        squareTabs.alignment = .center
        squareTabs.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(squareTabs)

        let search = UIButton(type: .system)
        search.setImage(UIImage(systemName: "magnifyingglass"), for: .normal)
        search.tintColor = .white
        search.backgroundColor = UIColor(white: 1, alpha: 0.12)
        search.layer.cornerRadius = 19
        search.translatesAutoresizingMaskIntoConstraints = false
        search.addTarget(self, action: #selector(searchTapped), for: .touchUpInside)
        topBar.addSubview(search)

        let compose = UIButton(type: .system)
        compose.setImage(UIImage(systemName: "square.and.pencil"), for: .normal)
        compose.tintColor = Theme.Color.androidBgTop
        compose.backgroundColor = Theme.Color.androidAccent
        compose.layer.cornerRadius = 19
        compose.translatesAutoresizingMaskIntoConstraints = false
        compose.addTarget(self, action: #selector(composeTapped), for: .touchUpInside)
        topBar.addSubview(compose)

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topBar.heightAnchor.constraint(equalToConstant: showsFeedTabs ? 46 : 0),

            squareTabs.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 16),
            squareTabs.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            compose.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -12),
            compose.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            compose.widthAnchor.constraint(equalToConstant: 38),
            compose.heightAnchor.constraint(equalToConstant: 38),

            search.trailingAnchor.constraint(equalTo: compose.leadingAnchor, constant: -10),
            search.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            search.widthAnchor.constraint(equalToConstant: 38),
            search.heightAnchor.constraint(equalToConstant: 38)
        ])

        rebuildSquareTabs()
    }

    /// 三个固定 Tab(安卓:关注 / 全部 / 最新),选中项黄绿加粗。
    private func rebuildSquareTabs() {
        squareTabs.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, title) in ["关注", "全部", "最新"].enumerated() {
            let button = UIButton(type: .system)
            button.setTitle(title, for: .normal)
            button.titleLabel?.font = index == selectedTab
                ? UIFont.systemFont(ofSize: 18, weight: .bold)
                : UIFont.systemFont(ofSize: 16, weight: .regular)
            button.setTitleColor(index == selectedTab
                                 ? Theme.Color.androidAccent
                                 : UIColor(white: 1, alpha: 0.75), for: .normal)
            button.tag = index
            button.addTarget(self, action: #selector(squareTabTapped(_:)), for: .touchUpInside)
            squareTabs.addArrangedSubview(button)
        }
    }

    @objc private func squareTabTapped(_ sender: UIButton) {
        guard sender.tag != selectedTab else { return }
        selectedTab = sender.tag
        rebuildSquareTabs()
        Task { await reload() }
    }

    @objc private func searchTapped() {
        let controller = SearchViewController()
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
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
                        ("pageSize", pageSize),
                        ("type", feedType),
                        ("toUserId", userIdFilter)
                    ),
                    requiresAuth: AuthManager.shared.isLoggedIn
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

    /// tab -> 后端 type:关注 2 / 全部 1 / 最新 3。
    private var feedType: Int {
        switch selectedTab {
        case 0: return 2
        case 1: return 1
        default: return 3
        }
    }

    private func toggleLike(for post: DynamicPost) {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        guard !busyIds.contains(post.id) else { return }
        busyIds.insert(post.id)
        let target = !post.isLiked
        apply(post.toggledLike())
        Task {
            do {
                try await DynamicService.setPraise(id: post.id, liked: target)
                await MainActor.run { self.busyIds.remove(post.id) }
            } catch {
                await MainActor.run {
                    self.busyIds.remove(post.id)
                    self.apply(post)
                    self.showError(error)
                }
            }
        }
    }

    private func toggleFollow(for post: DynamicPost) {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        guard !post.userId.isEmpty, !busyIds.contains(post.id) else { return }
        busyIds.insert(post.id)
        let target = !post.isFollowing
        apply(post.toggledFollow())
        Task {
            do {
                _ = try await SocialService.toggleFollow(userId: post.userId,
                                                        currentlyFollowing: !target)
                await MainActor.run { self.busyIds.remove(post.id) }
            } catch {
                await MainActor.run {
                    self.busyIds.remove(post.id)
                    self.apply(post)
                    self.showError(error)
                }
            }
        }
    }

    private func apply(_ post: DynamicPost) {
        guard let index = posts.firstIndex(where: { $0.id == post.id }) else { return }
        posts[index] = post
        // 只更新这一行,避免整表重绘导致滚动跳动。
        let indexPath = IndexPath(row: index, section: 0)
        if tableView.indexPathsForVisibleRows?.contains(indexPath) == true {
            tableView.reloadRows(at: [indexPath], with: .none)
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
            let post = posts[indexPath.row]
            cell.configure(with: post)
            cell.onLike = { [weak self] in self?.toggleLike(for: post) }
            cell.onFollow = { [weak self] in self?.toggleFollow(for: post) }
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

    var onLike: (() -> Void)?
    var onFollow: (() -> Void)?

    private let likeButton = UIButton(type: .custom)
    private let card = UIView()
    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let genderLabel = UILabel()
    private let followButton = UIButton(type: .system)
    private let contentLabel = UILabel()
    private let imagesStack = UIStackView()
    private let timeLabel = UILabel()
    private let likeIcon = UIImageView()
    private let likeLabel = UILabel()
    private let commentIcon = UIImageView()
    private let commentLabel = UILabel()

    /// 图片区高度。无图时归零,避免残留空白。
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

        // 安卓的卡片是比背景略亮一档的深绿,不是纯黑
        card.backgroundColor = UIColor(hex: 0x0C2A1D)
        card.layer.cornerRadius = 12
        card.clipsToBounds = true
        card.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(card)

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 22
        avatarView.backgroundColor = UIColor(white: 1, alpha: 0.08)
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(avatarView)

        nameLabel.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
        nameLabel.textColor = .white
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(nameLabel)

        // 安卓在昵称后跟一个性别符号(蓝 ♂ / 粉 ♀)
        genderLabel.font = UIFont.systemFont(ofSize: 15, weight: .bold)
        genderLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(genderLabel)

        followButton.setTitle("已关注", for: .normal)
        followButton.titleLabel?.font = Theme.Font.footnote
        followButton.setTitleColor(UIColor(white: 1, alpha: 0.85), for: .normal)
        followButton.backgroundColor = UIColor(white: 1, alpha: 0.12)
        followButton.layer.cornerRadius = 15
        followButton.addTarget(self, action: #selector(followTapped), for: .touchUpInside)
        followButton.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(followButton)

        contentLabel.font = UIFont.systemFont(ofSize: 17, weight: .regular)
        contentLabel.textColor = .white
        contentLabel.numberOfLines = 0
        contentLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(contentLabel)

        imagesStack.axis = .horizontal
        imagesStack.spacing = 6
        imagesStack.alignment = .top
        imagesStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(imagesStack)

        timeLabel.font = Theme.Font.footnote
        timeLabel.textColor = UIColor(white: 1, alpha: 0.45)
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(timeLabel)

        for (icon, symbol) in [(likeIcon, "heart"), (commentIcon, "bubble.left")] {
            icon.image = UIImage(systemName: symbol)
            icon.tintColor = UIColor(white: 1, alpha: 0.45)
            icon.contentMode = .scaleAspectFit
            icon.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(icon)
            icon.widthAnchor.constraint(equalToConstant: 16).isActive = true
            icon.heightAnchor.constraint(equalToConstant: 16).isActive = true
        }

        for label in [likeLabel, commentLabel] {
            label.font = Theme.Font.footnote
            label.textColor = UIColor(white: 1, alpha: 0.45)
            label.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(label)
        }

        likeButton.backgroundColor = .clear
        likeButton.addTarget(self, action: #selector(likeTapped), for: .touchUpInside)
        likeButton.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(likeButton)

        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 5),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -5),

            avatarView.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            avatarView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            avatarView.widthAnchor.constraint(equalToConstant: 44),
            avatarView.heightAnchor.constraint(equalToConstant: 44),

            nameLabel.centerYAnchor.constraint(equalTo: avatarView.centerYAnchor),
            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),

            genderLabel.centerYAnchor.constraint(equalTo: nameLabel.centerYAnchor),
            genderLabel.leadingAnchor.constraint(equalTo: nameLabel.trailingAnchor, constant: 5),

            followButton.centerYAnchor.constraint(equalTo: avatarView.centerYAnchor),
            followButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            followButton.heightAnchor.constraint(equalToConstant: 30),
            followButton.widthAnchor.constraint(equalToConstant: 76),

            contentLabel.topAnchor.constraint(equalTo: avatarView.bottomAnchor, constant: 12),
            contentLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            contentLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),

            imagesStack.topAnchor.constraint(equalTo: contentLabel.bottomAnchor, constant: 10),
            imagesStack.leadingAnchor.constraint(equalTo: contentLabel.leadingAnchor),
            imagesStack.trailingAnchor.constraint(lessThanOrEqualTo: contentLabel.trailingAnchor),

            timeLabel.topAnchor.constraint(equalTo: imagesStack.bottomAnchor, constant: 12),
            timeLabel.leadingAnchor.constraint(equalTo: contentLabel.leadingAnchor),

            commentLabel.centerYAnchor.constraint(equalTo: timeLabel.centerYAnchor),
            commentLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            commentIcon.centerYAnchor.constraint(equalTo: timeLabel.centerYAnchor),
            commentIcon.trailingAnchor.constraint(equalTo: commentLabel.leadingAnchor, constant: -4),

            likeLabel.centerYAnchor.constraint(equalTo: timeLabel.centerYAnchor),
            likeLabel.trailingAnchor.constraint(equalTo: commentIcon.leadingAnchor, constant: -29),
            likeIcon.centerYAnchor.constraint(equalTo: timeLabel.centerYAnchor),
            likeIcon.trailingAnchor.constraint(equalTo: likeLabel.leadingAnchor, constant: -4),

            likeButton.leadingAnchor.constraint(equalTo: likeIcon.leadingAnchor),
            likeButton.trailingAnchor.constraint(equalTo: likeLabel.trailingAnchor),
            likeButton.topAnchor.constraint(equalTo: likeIcon.topAnchor, constant: -10),
            likeButton.bottomAnchor.constraint(equalTo: likeIcon.bottomAnchor, constant: 10),

            timeLabel.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14)
        ])

        let height = imagesStack.heightAnchor.constraint(equalToConstant: 110)
        height.isActive = true
        imagesHeightConstraint = height
    }

    func configure(with post: DynamicPost) {
        nameLabel.text = post.nickname
        contentLabel.text = post.content
        timeLabel.text = post.postedAt
        avatarView.setImage(url: post.avatar.flatMap(URL.init(string:)))
        likeLabel.text = "\(post.likeCount)"
        commentLabel.text = "\(post.commentCount)"
        likeIcon.image = UIImage(systemName: post.isLiked ? "heart.fill" : "heart")
        likeIcon.tintColor = post.isLiked
            ? UIColor(hex: 0xFF5A7A)
            : UIColor(white: 1, alpha: 0.45)
        likeLabel.textColor = post.isLiked
            ? UIColor(hex: 0xFF5A7A)
            : UIColor(white: 1, alpha: 0.45)
        followButton.setTitle(post.isFollowing ? "已关注" : "关注", for: .normal)

        // 安卓沿用 ♂ / ♀ 字符
        switch post.sex {
        case 1:
            genderLabel.text = "♂"
            genderLabel.textColor = UIColor(hex: 0x3D9BFF)
        case 2:
            genderLabel.text = "♀"
            genderLabel.textColor = UIColor(hex: 0xFF6FA5)
        default:
            genderLabel.text = nil
        }

        // 安卓是固定尺寸缩略图,不是铺满整行
        imagesStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let images = Array(post.images.prefix(3))
        if images.isEmpty, post.videoURL != nil {
            imagesStack.isHidden = false
            imagesHeightConstraint?.constant = 110
            let view = UIView()
            view.backgroundColor = UIColor(white: 1, alpha: 0.08)
            view.layer.cornerRadius = 8
            view.widthAnchor.constraint(equalToConstant: 110).isActive = true
            view.heightAnchor.constraint(equalToConstant: 110).isActive = true
            let icon = UIImageView(image: UIImage(systemName: "play.circle.fill"))
            icon.tintColor = .white
            icon.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(icon)
            NSLayoutConstraint.activate([
                icon.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                icon.centerYAnchor.constraint(equalTo: view.centerYAnchor),
                icon.widthAnchor.constraint(equalToConstant: 36),
                icon.heightAnchor.constraint(equalToConstant: 36)
            ])
            imagesStack.addArrangedSubview(view)
            return
        }

        imagesStack.isHidden = images.isEmpty
        imagesHeightConstraint?.constant = images.isEmpty ? 0 : 110

        for urlString in images {
            let view = UIImageView()
            view.contentMode = .scaleAspectFill
            view.clipsToBounds = true
            view.layer.cornerRadius = 8
            view.backgroundColor = UIColor(white: 1, alpha: 0.06)
            view.setImage(url: URL(string: urlString))
            view.widthAnchor.constraint(equalToConstant: 110).isActive = true
            view.heightAnchor.constraint(equalToConstant: 110).isActive = true
            imagesStack.addArrangedSubview(view)
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imagesStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        imagesStack.isHidden = false
        imagesHeightConstraint?.constant = 110
        onLike = nil
        onFollow = nil
    }

    @objc private func likeTapped() { onLike?() }
    @objc private func followTapped() { onFollow?() }
}
