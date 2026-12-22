import UIKit

/// 动态详情 + 评论。
///
/// 对应 Android `DynamicDetailsActivity`。
/// 上半部分是动态本身,下半部分是评论列表,底部固定输入栏。
///
/// 用 `UITableView` 的 `tableHeaderView` 承载动态内容,而不是塞进第一个 cell ——
/// 这样 header 会随内容一起滚动,但不会参与 cell 复用,
/// 图片九宫格的高度变化也不会影响其它 cell 的布局计算。
final class DynamicDetailViewController: BaseViewController {

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let inputBar = UIView()
    private let inputField = UITextField()
    private let sendButton = UIButton(type: .system)
    private let emptyLabel = UILabel()

    private let post: DynamicPost
    private var comments: [DynamicComment] = []
    private var isSending = false

    init(post: DynamicPost) {
        self.post = post
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "动态详情"
        if post.userId != (AuthManager.shared.currentUser?.id ?? "") {
            navigationItem.rightBarButtonItem = UIBarButtonItem(
                title: "举报", style: .plain, target: self, action: #selector(reportTapped)
            )
        }
        setupUI()
        tableView.tableHeaderView = makeHeader()
        Task { await loadComments() }
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 72
        tableView.dataSource = self
        tableView.register(CommentCell.self, forCellReuseIdentifier: CommentCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        inputBar.backgroundColor = Theme.Color.surface
        inputBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(inputBar)

        inputField.attributedPlaceholder = NSAttributedString(
            string: "写评论…",
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
        inputField.font = Theme.Font.footnote
        inputField.textColor = Theme.Color.textPrimary
        inputField.backgroundColor = Theme.Color.surfaceElevated
        inputField.layer.cornerRadius = 16
        inputField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        inputField.leftViewMode = .always
        inputField.returnKeyType = .send
        inputField.delegate = self
        inputField.translatesAutoresizingMaskIntoConstraints = false
        inputBar.addSubview(inputField)

        sendButton.setTitle("发送", for: .normal)
        sendButton.titleLabel?.font = Theme.Font.footnote
        sendButton.setTitleColor(Theme.Color.brand, for: .normal)
        sendButton.addTarget(self, action: #selector(sendTapped), for: .touchUpInside)
        sendButton.translatesAutoresizingMaskIntoConstraints = false
        inputBar.addSubview(sendButton)

        emptyLabel.text = "还没有评论,来说两句"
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
            tableView.bottomAnchor.constraint(equalTo: inputBar.topAnchor),

            inputBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            inputBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            inputBar.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            inputBar.heightAnchor.constraint(equalToConstant: 56),

            inputField.leadingAnchor.constraint(equalTo: inputBar.leadingAnchor, constant: 16),
            inputField.centerYAnchor.constraint(equalTo: inputBar.centerYAnchor),
            inputField.heightAnchor.constraint(equalToConstant: 36),

            sendButton.leadingAnchor.constraint(equalTo: inputField.trailingAnchor, constant: 10),
            sendButton.trailingAnchor.constraint(equalTo: inputBar.trailingAnchor, constant: -16),
            sendButton.centerYAnchor.constraint(equalTo: inputBar.centerYAnchor),
            sendButton.widthAnchor.constraint(equalToConstant: 44),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: tableView.centerYAnchor)
        ])
    }

    // MARK: - 头部

    private func makeHeader() -> UIView {
        let container = UIView()
        let width = UIScreen.main.bounds.width - 32

        let authorRow = UIStackView()
        authorRow.axis = .horizontal
        authorRow.spacing = 10
        authorRow.translatesAutoresizingMaskIntoConstraints = false

        let avatar = UIImageView()
        avatar.contentMode = .scaleAspectFill
        avatar.clipsToBounds = true
        avatar.layer.cornerRadius = 18
        avatar.backgroundColor = Theme.Color.surfaceElevated
        avatar.setImage(url: post.avatar.flatMap(URL.init(string:)))
        avatar.widthAnchor.constraint(equalToConstant: 36).isActive = true
        avatar.heightAnchor.constraint(equalToConstant: 36).isActive = true

        let nameStack = UIStackView()
        nameStack.axis = .vertical
        nameStack.spacing = 2

        let name = UILabel()
        name.text = post.nickname
        name.font = Theme.Font.bodyMedium
        name.textColor = Theme.Color.textPrimary

        let time = UILabel()
        time.text = post.relativeTime
        time.font = Theme.Font.caption
        time.textColor = Theme.Color.textTertiary

        nameStack.addArrangedSubview(name)
        nameStack.addArrangedSubview(time)

        authorRow.addArrangedSubview(avatar)
        authorRow.addArrangedSubview(nameStack)

        let content = UILabel()
        content.text = post.content
        content.font = Theme.Font.body
        content.textColor = Theme.Color.textPrimary
        content.numberOfLines = 0
        content.translatesAutoresizingMaskIntoConstraints = false

        let meta = UILabel()
        meta.text = "\(post.likeCount) 赞 · \(post.commentCount) 评论"
        meta.font = Theme.Font.caption
        meta.textColor = Theme.Color.textTertiary
        meta.translatesAutoresizingMaskIntoConstraints = false

        let sections = UILabel()
        sections.text = "全部评论"
        sections.font = Theme.Font.footnote
        sections.textColor = Theme.Color.textSecondary
        sections.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(authorRow)
        container.addSubview(content)
        container.addSubview(meta)
        container.addSubview(sections)

        NSLayoutConstraint.activate([
            authorRow.topAnchor.constraint(equalTo: container.topAnchor, constant: 14),
            authorRow.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            authorRow.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -16),

            content.topAnchor.constraint(equalTo: authorRow.bottomAnchor, constant: 12),
            content.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),

            meta.topAnchor.constraint(equalTo: content.bottomAnchor, constant: 10),
            meta.leadingAnchor.constraint(equalTo: content.leadingAnchor),

            sections.topAnchor.constraint(equalTo: meta.bottomAnchor, constant: 16),
            sections.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            sections.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -8)
        ])

        // 手动算高度:tableHeaderView 不会自动布局
        container.frame = CGRect(x: 0, y: 0, width: width, height: 220)
        container.layoutIfNeeded()
        let size = container.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        container.frame.size.height = max(140, size.height)
        return container
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        Task { await loadComments() }
    }

    private func loadComments() async {
        do {
            let list = try await DynamicCommentService.fetch(dynamicId: post.id)
            await MainActor.run {
                comments = list
                refreshControl.endRefreshing()
                tableView.reloadData()
                emptyLabel.isHidden = !list.isEmpty
            }
        } catch {
            await MainActor.run {
                refreshControl.endRefreshing()
                emptyLabel.isHidden = !comments.isEmpty
                showError(error)
            }
        }
    }

    @objc private func reportTapped() {
        guard !post.id.isEmpty else { return }
        let controller = ReportViewController(type: .dynamic,
                                              userId: post.userId,
                                              resourceId: post.id)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func sendTapped() {
        guard !isSending else { return }
        view.endEditing(true)

        let text = inputField.text ?? ""
        if let problem = CommentValidator.validate(text) {
            showToast(problem.message)
            return
        }

        isSending = true
        Task {
            do {
                try await DynamicCommentService.post(dynamicId: post.id, content: text)
                await MainActor.run {
                    self.isSending = false
                    self.inputField.text = ""
                    self.showToast("已发表")
                    Task { await self.loadComments() }
                }
            } catch {
                await MainActor.run {
                    self.isSending = false
                    self.showError(error)
                }
            }
        }
    }
}

// MARK: - 输入框

extension DynamicDetailViewController: UITextFieldDelegate {

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        sendTapped()
        return true
    }
}

// MARK: - 评论列表

extension DynamicDetailViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        comments.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: CommentCell.reuseID, for: indexPath)
        guard let cell = cell as? CommentCell, comments.indices.contains(indexPath.row) else {
            return cell
        }
        cell.configure(with: comments[indexPath.row])
        return cell
    }
}

// MARK: - 评论 cell

private final class CommentCell: UITableViewCell {

    static let reuseID = "CommentCell"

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

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 16
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(avatarView)

        nameLabel.font = Theme.Font.caption
        nameLabel.textColor = Theme.Color.textSecondary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        contentLabel.font = Theme.Font.footnote
        contentLabel.textColor = Theme.Color.textPrimary
        contentLabel.numberOfLines = 0
        contentLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(contentLabel)

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(timeLabel)

        NSLayoutConstraint.activate([
            avatarView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            avatarView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            avatarView.widthAnchor.constraint(equalToConstant: 32),
            avatarView.heightAnchor.constraint(equalToConstant: 32),

            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),
            nameLabel.topAnchor.constraint(equalTo: avatarView.topAnchor),

            contentLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            contentLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            contentLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),

            timeLabel.leadingAnchor.constraint(equalTo: contentLabel.leadingAnchor),
            timeLabel.topAnchor.constraint(equalTo: contentLabel.bottomAnchor, constant: 4),
            timeLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10)
        ])
    }

    func configure(with comment: DynamicComment) {
        nameLabel.text = comment.nickname
        contentLabel.text = comment.displayContent
        timeLabel.text = comment.relativeTime
        avatarView.setImage(url: comment.avatar.flatMap(URL.init(string:)))
    }
}
