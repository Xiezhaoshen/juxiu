import UIKit
import AVKit
import AVFoundation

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
    private let cancelReplyButton = UIButton(type: .system)
    private let emptyLabel = UILabel()

    private var post: DynamicPost
    /// 从消息/深链按 ID 进入时的动态 ID;为 nil 表示列表里已经拿到了完整 post。
    private let postId: String?
    private var comments: [DynamicComment] = []
    private var replies: [String: [DynamicReply]] = [:]
    private var expandedCommentIds: Set<String> = []
    private var rows: [CommentRow] = []
    private var replyingTo: (commentId: String, parentId: String, nickname: String)?
    private var isSending = false

    private enum CommentRow {
        case comment(DynamicComment)
        case reply(DynamicReply, parentId: String)
    }

    init(post: DynamicPost) {
        self.post = post
        self.postId = nil
        super.init(nibName: nil, bundle: nil)
    }

    /// 只拿得到动态 ID 时使用,进入页面后再拉 `queryById`。
    init(postId: String) {
        self.post = DynamicPost(JSONObject(["id": postId]))
        self.postId = postId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "动态详情"
        setupUI()
        if let postId {
            Task { await loadPost(postId) }
        } else {
            updateReportButton()
            tableView.tableHeaderView = makeHeader()
            Task { await loadComments() }
        }
    }

    private func updateReportButton() {
        guard !post.userId.isEmpty,
              post.userId != (AuthManager.shared.currentUser?.id ?? "") else {
            navigationItem.rightBarButtonItem = nil
            return
        }
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "举报", style: .plain, target: self, action: #selector(reportTapped)
        )
    }

    private func loadPost(_ id: String) async {
        showLoading("加载中")
        do {
            let detail = try await DynamicService.fetchDetail(id: id)
            await MainActor.run {
                self.hideLoading()
                self.post = detail
                self.updateReportButton()
                self.tableView.tableHeaderView = self.makeHeader()
                self.tableView.reloadData()
            }
            await loadComments()
        } catch {
            await MainActor.run {
                self.hideLoading()
                self.emptyLabel.text = "动态已删除或不存在"
                self.emptyLabel.isHidden = false
                self.showError(error)
            }
        }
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

        cancelReplyButton.setTitle("取消", for: .normal)
        cancelReplyButton.titleLabel?.font = Theme.Font.caption
        cancelReplyButton.setTitleColor(Theme.Color.textTertiary, for: .normal)
        cancelReplyButton.frame = CGRect(x: 0, y: 0, width: 48, height: 36)
        cancelReplyButton.isHidden = true
        cancelReplyButton.addTarget(self, action: #selector(cancelReplyTapped), for: .touchUpInside)
        inputField.rightView = cancelReplyButton
        inputField.rightViewMode = .always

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

        let mediaView = makeMediaView()
        if let mediaView {
            container.addSubview(mediaView)
            NSLayoutConstraint.activate([
                mediaView.topAnchor.constraint(equalTo: content.bottomAnchor, constant: 10),
                mediaView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
                mediaView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
                meta.topAnchor.constraint(equalTo: mediaView.bottomAnchor, constant: 10)
            ])
        } else {
            meta.topAnchor.constraint(equalTo: content.bottomAnchor, constant: 10).isActive = true
        }

        NSLayoutConstraint.activate([
            authorRow.topAnchor.constraint(equalTo: container.topAnchor, constant: 14),
            authorRow.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            authorRow.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -16),

            content.topAnchor.constraint(equalTo: authorRow.bottomAnchor, constant: 12),
            content.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),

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

    private func makeMediaView() -> UIView? {
        if let videoString = post.videoURL, let url = URL(string: videoString) {
            let button = UIButton(type: .system)
            button.backgroundColor = Theme.Color.surfaceElevated
            button.layer.cornerRadius = Theme.Metric.cornerMedium
            button.setTitle("▶ 播放视频", for: .normal)
            button.titleLabel?.font = Theme.Font.bodyMedium
            button.setTitleColor(.white, for: .normal)
            button.heightAnchor.constraint(equalToConstant: 180).isActive = true
            button.addAction(UIAction { [weak self] _ in
                self?.playVideo(url)
            }, for: .touchUpInside)
            return button
        }

        let urls = Array(post.images.prefix(3))
        guard !urls.isEmpty else { return nil }
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 6
        stack.distribution = .fillEqually
        stack.heightAnchor.constraint(equalToConstant: 110).isActive = true
        for urlString in urls {
            let imageView = UIImageView()
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            imageView.layer.cornerRadius = 8
            imageView.backgroundColor = Theme.Color.surfaceElevated
            imageView.setImage(url: URL(string: urlString))
            stack.addArrangedSubview(imageView)
        }
        return stack
    }

    private func playVideo(_ url: URL) {
        let player = AVPlayer(url: url)
        let controller = AVPlayerViewController()
        controller.player = player
        present(controller, animated: true) {
            player.play()
        }
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        Task { await loadComments() }
    }

    private func loadComments() async {
        do {
            let list = try await DynamicCommentService.fetch(dynamicId: post.id)
            var loadedReplies: [String: [DynamicReply]] = [:]
            for commentId in expandedCommentIds {
                if let items = try? await DynamicCommentService.fetchReplies(commentId: commentId) {
                    loadedReplies[commentId] = items
                }
            }
            await MainActor.run {
                comments = list
                replies = loadedReplies
                refreshControl.endRefreshing()
                emptyLabel.isHidden = !list.isEmpty
                rebuildRows()
            }
        } catch {
            await MainActor.run {
                refreshControl.endRefreshing()
                emptyLabel.isHidden = !comments.isEmpty
                showError(error)
            }
        }
    }

    private func rebuildRows() {
        var result: [CommentRow] = []
        for comment in comments {
            result.append(.comment(comment))
            if expandedCommentIds.contains(comment.id) {
                for reply in replies[comment.id] ?? [] {
                    result.append(.reply(reply, parentId: comment.id))
                }
            }
        }
        rows = result
        tableView.reloadData()
    }

    private func loadReplies(for commentId: String) async {
        do {
            let items = try await DynamicCommentService.fetchReplies(commentId: commentId)
            await MainActor.run {
                replies[commentId] = items
                expandedCommentIds.insert(commentId)
                rebuildRows()
            }
        } catch {
            await MainActor.run { showError(error) }
        }
    }

    private func toggleReplies(for comment: DynamicComment) {
        if expandedCommentIds.contains(comment.id) {
            expandedCommentIds.remove(comment.id)
            rebuildRows()
        } else {
            Task { await loadReplies(for: comment.id) }
        }
    }

    private func startReply(commentId: String, parentId: String, nickname: String) {
        replyingTo = (commentId: commentId, parentId: parentId, nickname: nickname)
        updateInputPlaceholder()
        inputField.becomeFirstResponder()
    }

    private func updateInputPlaceholder() {
        let text: String
        if let replyingTo {
            text = "回复 @\(replyingTo.nickname)"
        } else {
            text = "写评论…"
        }
        inputField.attributedPlaceholder = NSAttributedString(
            string: text,
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
        cancelReplyButton.isHidden = replyingTo == nil
    }

    @objc private func cancelReplyTapped() {
        replyingTo = nil
        updateInputPlaceholder()
        inputField.resignFirstResponder()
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

        let replyTarget = replyingTo
        isSending = true
        Task {
            do {
                if let replyTarget {
                    try await DynamicCommentService.postReply(commentId: replyTarget.commentId,
                                                              content: text)
                } else {
                    try await DynamicCommentService.post(dynamicId: post.id, content: text)
                }
                await MainActor.run {
                    self.isSending = false
                    self.inputField.text = ""
                    self.replyingTo = nil
                    self.updateInputPlaceholder()
                    if let replyTarget {
                        self.expandedCommentIds.insert(replyTarget.parentId)
                        self.showToast("已回复")
                    } else {
                        self.showToast("已发表")
                    }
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
        rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: CommentCell.reuseID, for: indexPath)
        guard let cell = cell as? CommentCell, rows.indices.contains(indexPath.row) else {
            return cell
        }

        switch rows[indexPath.row] {
        case let .comment(comment):
            cell.configure(comment: comment,
                           replyCount: comment.replyCount,
                           isExpanded: expandedCommentIds.contains(comment.id))
            cell.onReply = { [weak self] in
                self?.startReply(commentId: comment.id,
                                 parentId: comment.id,
                                 nickname: comment.nickname)
            }
            cell.onToggleReplies = { [weak self] in
                self?.toggleReplies(for: comment)
            }
        case let .reply(reply, parentId):
            cell.configure(reply: reply)
            cell.onReply = { [weak self] in
                self?.startReply(commentId: reply.id,
                                 parentId: parentId,
                                 nickname: reply.nickname)
            }
            cell.onToggleReplies = nil
        }
        return cell
    }
}

// MARK: - 评论 cell

private final class CommentCell: UITableViewCell {

    static let reuseID = "CommentCell"

    var onReply: (() -> Void)?
    var onToggleReplies: (() -> Void)?

    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let contentLabel = UILabel()
    private let timeLabel = UILabel()
    private let replyButton = UIButton(type: .system)
    private let expandButton = UIButton(type: .system)
    private let footerStack = UIStackView()
    private var avatarLeading: NSLayoutConstraint?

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

        replyButton.setTitle("回复", for: .normal)
        replyButton.titleLabel?.font = Theme.Font.caption
        replyButton.setTitleColor(Theme.Color.brand, for: .normal)
        replyButton.addTarget(self, action: #selector(replyTapped), for: .touchUpInside)

        expandButton.titleLabel?.font = Theme.Font.caption
        expandButton.setTitleColor(Theme.Color.textSecondary, for: .normal)
        expandButton.addTarget(self, action: #selector(expandTapped), for: .touchUpInside)

        footerStack.axis = .horizontal
        footerStack.alignment = .center
        footerStack.spacing = 12
        footerStack.translatesAutoresizingMaskIntoConstraints = false
        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        footerStack.addArrangedSubview(timeLabel)
        footerStack.addArrangedSubview(spacer)
        footerStack.addArrangedSubview(expandButton)
        footerStack.addArrangedSubview(replyButton)
        contentView.addSubview(footerStack)

        let leading = avatarView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16)
        avatarLeading = leading

        NSLayoutConstraint.activate([
            leading,
            avatarView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            avatarView.widthAnchor.constraint(equalToConstant: 32),
            avatarView.heightAnchor.constraint(equalToConstant: 32),

            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),
            nameLabel.topAnchor.constraint(equalTo: avatarView.topAnchor),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -16),

            contentLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            contentLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            contentLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),

            footerStack.leadingAnchor.constraint(equalTo: contentLabel.leadingAnchor),
            footerStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            footerStack.topAnchor.constraint(equalTo: contentLabel.bottomAnchor, constant: 4),
            footerStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
            footerStack.heightAnchor.constraint(greaterThanOrEqualToConstant: 24)
        ])
    }

    func configure(comment: DynamicComment, replyCount: Int, isExpanded: Bool) {
        avatarLeading?.constant = 16
        nameLabel.text = comment.nickname
        contentLabel.text = comment.displayContent
        timeLabel.text = comment.relativeTime
        avatarView.setImage(url: comment.avatar.flatMap(URL.init(string:)))
        expandButton.isHidden = replyCount <= 0 && !isExpanded
        expandButton.setTitle(isExpanded ? "收起回复" : "展开 \(replyCount) 条回复", for: .normal)
    }

    func configure(reply: DynamicReply) {
        avatarLeading?.constant = 44
        nameLabel.text = reply.nickname
        let prefix = reply.replyToName.map { "回复 @\($0)：" } ?? ""
        contentLabel.text = prefix + reply.displayContent
        timeLabel.text = reply.relativeTime
        avatarView.setImage(url: reply.avatar.flatMap(URL.init(string:)))
        expandButton.isHidden = true
    }

    @objc private func replyTapped() {
        onReply?()
    }

    @objc private func expandTapped() {
        onToggleReplies?()
    }
}
