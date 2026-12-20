import UIKit

/// 公会申请的审核进度。
///
/// 对应接口 `union/union/applyDetail` —— 返回当前用户最近一次提交的 Union,
/// 没有提交过时返回 `data: null`。
///
/// 这个页面存在的意义:创建公会是「提交 → 人工审核 → 结果」的异步流程,
/// 不给用户一个能查状态的地方,他只能反复点创建、被提示"已有申请在审核中"。
final class GuildApplyStatusViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let statusCard = UIView()
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let retryButton = UIButton(type: .system)
    private let refreshControl = UIRefreshControl()

    private var union: Guild?
    private var isLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "我的公会申请"
        setupUI()
        Task { await load() }
    }

    private func setupUI() {
        scrollView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 14
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20)
        ])

        statusCard.backgroundColor = Theme.Color.surface
        statusCard.layer.cornerRadius = Theme.Metric.cornerLarge
        statusCard.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = Theme.Font.headline
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        statusCard.addSubview(titleLabel)

        detailLabel.font = Theme.Font.footnote
        detailLabel.textColor = Theme.Color.textSecondary
        detailLabel.numberOfLines = 0
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        statusCard.addSubview(detailLabel)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: statusCard.topAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: statusCard.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: statusCard.trailingAnchor, constant: -20),

            detailLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 10),
            detailLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            detailLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            detailLabel.bottomAnchor.constraint(equalTo: statusCard.bottomAnchor, constant: -20)
        ])

        contentStack.addArrangedSubview(statusCard)

        retryButton.setTitle("修改资料后重新提交", for: .normal)
        retryButton.titleLabel?.font = Theme.Font.title
        retryButton.setTitleColor(.white, for: .normal)
        retryButton.backgroundColor = Theme.Color.brand
        retryButton.layer.cornerRadius = 24
        retryButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        retryButton.isHidden = true
        retryButton.addTarget(self, action: #selector(reapply), for: .touchUpInside)
        contentStack.addArrangedSubview(retryButton)
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        Task { await load() }
    }

    private func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            let union = try await GuildService.fetchApplyDetail()
            await MainActor.run {
                self.union = union
                refreshControl.endRefreshing()
                render()
            }
        } catch {
            await MainActor.run {
                refreshControl.endRefreshing()
                showError(error)
            }
        }
    }

    private func render() {
        guard let union else {
            titleLabel.text = "未提交申请"
            titleLabel.textColor = Theme.Color.textPrimary
            detailLabel.text = "你还没有提交过公会创建申请。"
            retryButton.isHidden = false
            retryButton.setTitle("去创建公会", for: .normal)
            return
        }

        titleLabel.text = union.applyStatusText
        detailLabel.text = union.applyStatusDetail

        switch union.status {
        case .approved:
            titleLabel.textColor = Theme.Color.success
        case .rejected:
            titleLabel.textColor = Theme.Color.live
        case .reviewing:
            titleLabel.textColor = Theme.Color.gold
        case .none:
            titleLabel.textColor = Theme.Color.textPrimary
        }

        retryButton.isHidden = !union.canReapply
        retryButton.setTitle("修改资料后重新提交", for: .normal)
    }

    @objc private func reapply() {
        navigationController?.pushViewController(GuildCreateViewController(), animated: true)
    }
}
