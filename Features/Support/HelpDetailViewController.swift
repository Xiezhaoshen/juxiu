import UIKit
import WebKit

/// 帮助详情(对应 Android `HelpDetailActivity`)。
///
/// 内容有两种形态,和 Android 一样二选一:
/// - 以 `http` 开头:直接当网页 URL 打开
/// - 否则:按富文本 HTML 交给 WebView(补上图片/表格自适应样式)
final class HelpDetailViewController: BaseViewController {

    private let helpTitle: String
    private let content: String
    private let showsFeedbackEntry: Bool

    private let titleLabel = UILabel()
    private let webView = WKWebView()
    private let feedbackButton = UIButton(type: .system)

    init(title: String, content: String, showsFeedbackEntry: Bool = true) {
        self.helpTitle = title
        self.content = content
        self.showsFeedbackEntry = showsFeedbackEntry
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "问题详情"
        setupUI()
        renderContent()
    }

    // MARK: - 构建

    private func setupUI() {
        titleLabel.text = helpTitle
        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)

        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)

        var webBottomAnchor = view.bottomAnchor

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
            webBottomAnchor = feedbackButton.topAnchor
        }

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            titleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            webView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: webBottomAnchor)
        ])
    }

    // MARK: - 内容

    private func renderContent() {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.lowercased().hasPrefix("http"),
           let url = URL(string: trimmed) {
            webView.load(URLRequest(url: url))
            return
        }

        let body = trimmed.isEmpty ? "<p>暂无内容</p>" : trimmed
        webView.loadHTMLString(Self.htmlDocument(body), baseURL: nil)
    }

    /// 与 Android `HelpDetailActivity.setWebVIewImage` 一致:
    /// 只补齐 viewport 与图片/表格自适应,不改动原富文本。
    private static func htmlDocument(_ body: String) -> String {
        let head = """
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0">
        <style>
        body { margin: 0; padding: 16px; background: #0B0B0F; color: #F5F5F7;
               font-family: -apple-system; font-size: 15px; line-height: 1.7; }
        img { max-width: 100%; height: auto; }
        table { max-width: 100%; height: auto; }
        a { color: #EA4158; }
        </style>
        </head>
        """
        return "<html>\(head)<body>\(body)</body></html>"
    }

    @objc private func openFeedback() {
        navigationController?.pushViewController(FeedbackViewController(), animated: true)
    }
}
