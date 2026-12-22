import UIKit

/// 在线客服入口。
///
/// Android 拿到 `platformKf` 配置后打开 TUIKit 的 `TUIC2CChatActivity`;
/// iOS 当前没有接入 TUIKit,也没有 C2C 会话页,所以这里不伪造聊天界面,
/// 只展示客服账号并支持复制,同时提供「联系我们」「意见反馈」两个真实入口。
///
/// 等后续接入 IM 会话页时,把 `copyButton` 的点击替换成打开聊天即可。
final class CustomerServiceViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let introLabel = UILabel()
    private let statusLabel = UILabel()
    private let accountCard = UIView()
    private let accountTitleLabel = UILabel()
    private let accountIdLabel = UILabel()
    private let copyButton = UIButton(type: .system)
    private let chatButton = UIButton(type: .system)
    private let contactButton = UIButton(type: .system)
    private let feedbackButton = UIButton(type: .system)

    private var account: CustomerServiceAccount?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "在线客服"
        setupUI()
        Task { await load() }
    }

    // MARK: - 构建

    private func setupUI() {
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

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 20),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20)
        ])

        introLabel.text = "可直接私信平台客服，也可以复制客服账号，或通过「联系我们」中的电话、微信咨询。"
        introLabel.font = Theme.Font.footnote
        introLabel.textColor = Theme.Color.textSecondary
        introLabel.numberOfLines = 0
        contentStack.addArrangedSubview(introLabel)

        statusLabel.text = "正在加载客服配置…"
        statusLabel.font = Theme.Font.footnote
        statusLabel.textColor = Theme.Color.textTertiary
        statusLabel.numberOfLines = 0
        contentStack.addArrangedSubview(statusLabel)

        buildAccountCard()
        contentStack.addArrangedSubview(accountCard)
        accountCard.isHidden = true

        style(chatButton, title: "私信客服", filled: true)
        chatButton.addTarget(self, action: #selector(openChat), for: .touchUpInside)
        chatButton.isHidden = true
        contentStack.addArrangedSubview(chatButton)

        style(feedbackButton, title: "意见反馈", filled: false)
        feedbackButton.addTarget(self, action: #selector(openFeedback), for: .touchUpInside)
        contentStack.addArrangedSubview(feedbackButton)

        style(contactButton, title: "联系我们", filled: true)
        contactButton.addTarget(self, action: #selector(openContactUs), for: .touchUpInside)
        contentStack.addArrangedSubview(contactButton)
    }

    private func buildAccountCard() {
        accountCard.backgroundColor = Theme.Color.surface
        accountCard.layer.cornerRadius = Theme.Metric.cornerLarge

        accountTitleLabel.text = "平台客服"
        accountTitleLabel.font = Theme.Font.bodyMedium
        accountTitleLabel.textColor = Theme.Color.textPrimary
        accountTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        accountCard.addSubview(accountTitleLabel)

        accountIdLabel.font = Theme.Font.number
        accountIdLabel.textColor = Theme.Color.textSecondary
        accountIdLabel.numberOfLines = 0
        accountIdLabel.translatesAutoresizingMaskIntoConstraints = false
        accountCard.addSubview(accountIdLabel)

        copyButton.setTitle("复制客服账号", for: .normal)
        copyButton.titleLabel?.font = Theme.Font.footnote
        copyButton.setTitleColor(Theme.Color.brand, for: .normal)
        copyButton.addTarget(self, action: #selector(copyAccount), for: .touchUpInside)
        copyButton.translatesAutoresizingMaskIntoConstraints = false
        accountCard.addSubview(copyButton)

        NSLayoutConstraint.activate([
            accountTitleLabel.topAnchor.constraint(equalTo: accountCard.topAnchor, constant: 16),
            accountTitleLabel.leadingAnchor.constraint(equalTo: accountCard.leadingAnchor, constant: 16),
            accountTitleLabel.trailingAnchor.constraint(equalTo: accountCard.trailingAnchor, constant: -16),

            accountIdLabel.topAnchor.constraint(equalTo: accountTitleLabel.bottomAnchor, constant: 8),
            accountIdLabel.leadingAnchor.constraint(equalTo: accountTitleLabel.leadingAnchor),
            accountIdLabel.trailingAnchor.constraint(equalTo: accountTitleLabel.trailingAnchor),

            copyButton.topAnchor.constraint(equalTo: accountIdLabel.bottomAnchor, constant: 10),
            copyButton.leadingAnchor.constraint(equalTo: accountTitleLabel.leadingAnchor),
            copyButton.bottomAnchor.constraint(equalTo: accountCard.bottomAnchor, constant: -12)
        ])
    }

    private func style(_ button: UIButton, title: String, filled: Bool) {
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.title
        button.setTitleColor(filled ? .white : Theme.Color.textPrimary, for: .normal)
        button.backgroundColor = filled ? Theme.Color.brand : Theme.Color.surface
        button.layer.cornerRadius = 24
        button.heightAnchor.constraint(equalToConstant: 48).isActive = true
    }

    // MARK: - 数据

    private func load() async {
        do {
            let result = try await SupportService.fetchCustomerServiceAccount()
            await MainActor.run {
                account = result
                if let result {
                    accountTitleLabel.text = result.title
                    accountIdLabel.text = result.accountId
                    accountCard.isHidden = false
                    statusLabel.text = nil
                    statusLabel.isHidden = true
                    chatButton.isHidden = false
                } else {
                    accountCard.isHidden = true
                    statusLabel.isHidden = false
                    statusLabel.text = "平台暂未配置客服账号"
                    chatButton.isHidden = true
                }
            }
        } catch {
            await MainActor.run {
                accountCard.isHidden = true
                statusLabel.isHidden = false
                statusLabel.text = "客服配置加载失败，请稍后重试"
                showError(error)
            }
        }
    }

    @objc private func copyAccount() {
        guard let account, !account.accountId.isEmpty else {
            showToast("暂无客服账号")
            return
        }
        UIPasteboard.general.string = account.accountId
        showToast("客服账号已复制")
    }

    @objc private func openChat() {
        guard let account, !account.accountId.isEmpty else {
            showToast("暂无客服账号")
            return
        }
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let detail = ChatDetailViewController(peerId: account.accountId,
                                              peerName: account.title,
                                              peerAvatar: nil)
        detail.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(detail, animated: true)
    }

    @objc private func openContactUs() {
        navigationController?.pushViewController(ContactUsViewController(), animated: true)
    }

    @objc private func openFeedback() {
        navigationController?.pushViewController(FeedbackViewController(), animated: true)
    }
}
