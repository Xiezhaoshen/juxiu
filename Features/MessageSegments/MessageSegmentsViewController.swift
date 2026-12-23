import UIKit

/// 互动消息分段页。
///
/// 对应 Android `MessageCollectionActivity`(赞)与 `MessageCommentActivity`(评论)。
/// 「关注」与「收藏」见模型注释:后端没有对应接口/类型,没有建假页面。
final class MessageSegmentsViewController: BaseViewController {

    private let kind: MessageSegmentKind

    private let segmentTableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()
    private var items: [MessageSegmentItem] = []
    private var requestId = 0

    init(kind: MessageSegmentKind) {
        self.kind = kind
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = kind.title
        setupUI()
        load()
    }

    private func setupUI() {
        segmentTableView.backgroundColor = .clear
        segmentTableView.separatorStyle = .none
        segmentTableView.rowHeight = 84
        segmentTableView.dataSource = self
        segmentTableView.delegate = self
        segmentTableView.register(MessageSegmentCell.self,
                                  forCellReuseIdentifier: MessageSegmentCell.reuseID)
        segmentTableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        segmentTableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmentTableView)

        emptyLabel.text = kind.emptyText
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            segmentTableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            segmentTableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            segmentTableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            segmentTableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    @objc private func pullToRefresh() {
        load()
    }

    private func load() {
        guard AuthManager.shared.isLoggedIn else {
            refreshControl.endRefreshing()
            emptyLabel.text = "登录后查看消息"
            emptyLabel.isHidden = false
            return
        }
        requestId += 1
        let currentId = requestId
        let targetKind = kind
        Task {
            do {
                let result = try await MessageSegmentsService.fetch(kind: targetKind)
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.refreshControl.endRefreshing()
                    self.items = result
                    self.emptyLabel.text = self.kind.emptyText
                    self.emptyLabel.isHidden = !result.isEmpty
                    self.segmentTableView.reloadData()
                }
            } catch {
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.refreshControl.endRefreshing()
                    if self.items.isEmpty {
                        self.emptyLabel.text = (error as? LocalizedError)?.errorDescription ?? "加载失败"
                        self.emptyLabel.isHidden = false
                    }
                    self.showError(error)
                }
            }
        }
    }
}

// MARK: - 列表

extension MessageSegmentsViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: MessageSegmentCell.reuseID,
                                                for: indexPath)
        guard let cell = cell as? MessageSegmentCell, items.indices.contains(indexPath.row) else {
            return cell
        }
        cell.configure(with: items[indexPath.row])
        return cell
    }
}

// MARK: - 点击

extension MessageSegmentsViewController: UITableViewDelegate {

    /// 与安卓 `InteractionMessageActivity` 一致:评论(type 5)进用户主页,
    /// 赞(type 3/4)进动态详情。
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard items.indices.contains(indexPath.row) else { return }
        let item = items[indexPath.row]
        if item.type == 5 {
            guard !item.senderId.isEmpty else { return }
            let profile = UserProfileViewController(userId: item.senderId)
            profile.hidesBottomBarWhenPushed = true
            navigationController?.pushViewController(profile, animated: true)
            return
        }
        guard let resourceId = item.resourceId, !resourceId.isEmpty else {
            showToast("该动态已删除")
            return
        }
        let detail = DynamicDetailViewController(postId: resourceId)
        detail.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(detail, animated: true)
    }
}

// MARK: - 单元格

private final class MessageSegmentCell: UITableViewCell {

    static let reuseID = "MessageSegmentCell"

    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let contentLabel = UILabel()
    private let timeLabel = UILabel()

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

        contentLabel.font = Theme.Font.footnote
        contentLabel.textColor = Theme.Color.textSecondary
        contentLabel.numberOfLines = 2
        contentLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(contentLabel)

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary
        timeLabel.textAlignment = .right
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(timeLabel)

        NSLayoutConstraint.activate([
            avatarView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            avatarView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            avatarView.widthAnchor.constraint(equalToConstant: 40),
            avatarView.heightAnchor.constraint(equalToConstant: 40),

            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),
            nameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: timeLabel.leadingAnchor, constant: -8),

            timeLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            timeLabel.centerYAnchor.constraint(equalTo: nameLabel.centerYAnchor),

            contentLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            contentLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            contentLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            contentLabel.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -10)
        ])

        contentView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12).isActive = true
        contentView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12).isActive = true
        contentView.topAnchor.constraint(equalTo: topAnchor, constant: 4).isActive = true
        contentView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4).isActive = true
    }

    func configure(with item: MessageSegmentItem) {
        avatarView.setImage(url: item.avatar.flatMap(URL.init(string:)))
        nameLabel.text = item.senderName
        contentLabel.text = item.text
        timeLabel.text = item.displayTime
    }
}
