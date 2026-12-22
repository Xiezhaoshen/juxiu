import UIKit
import WebKit

/// 平台教学。
///
/// 安卓入口在「我的-更多服务-平台教学」,不是静态地址,而是从
/// `config/queryConfig?configGroup=protocol&configName=teachPlatform` 取链接后
/// 打开 WebView。这里复刻同样的取配置 + 内嵌浏览流程。
final class PlatformTeachingViewController: BaseViewController {

    private let webView = WKWebView()
    private let messageLabel = UILabel()
    private let retryButton = UIButton(type: .system)

    private var isLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "平台教学"
        setupUI()
        Task { await load() }
    }

    private func setupUI() {
        webView.navigationDelegate = self
        webView.isHidden = true
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)

        messageLabel.text = "正在加载平台教学…"
        messageLabel.font = Theme.Font.body
        messageLabel.textColor = Theme.Color.textSecondary
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(messageLabel)

        retryButton.setTitle("重新加载", for: .normal)
        retryButton.titleLabel?.font = Theme.Font.bodyMedium
        retryButton.setTitleColor(Theme.Color.brand, for: .normal)
        retryButton.isHidden = true
        retryButton.addTarget(self, action: #selector(retryTapped), for: .touchUpInside)
        retryButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(retryButton)

        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            messageLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            messageLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            messageLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            messageLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24),

            retryButton.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: 16),
            retryButton.centerXAnchor.constraint(equalTo: view.centerXAnchor)
        ])
    }

    @objc private func retryTapped() {
        Task { await load() }
    }

    private func load() async {
        guard !isLoading else { return }
        isLoading = true

        await MainActor.run {
            webView.isHidden = true
            messageLabel.text = "正在加载平台教学…"
            messageLabel.isHidden = false
            retryButton.isHidden = true
        }

        do {
            let config = try await TeachingService.fetchPlatformTeaching()
            await MainActor.run {
                isLoading = false
                navigationItem.title = config.title
                webView.isHidden = false
                messageLabel.isHidden = true
                retryButton.isHidden = true
                webView.load(URLRequest(url: config.url))
            }
        } catch {
            await MainActor.run {
                isLoading = false
                webView.isHidden = true
                messageLabel.text = "平台教学加载失败，请稍后重试"
                messageLabel.isHidden = false
                retryButton.isHidden = false
                showError(error)
            }
        }
    }

    private func showWebFailure() {
        webView.isHidden = true
        messageLabel.text = "平台教学页面打开失败，请稍后重试"
        messageLabel.isHidden = false
        retryButton.isHidden = false
    }
}

// MARK: - WebView 失败兜底

extension PlatformTeachingViewController: WKNavigationDelegate {

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        guard (error as? URLError)?.code != .cancelled else { return }
        showWebFailure()
    }

    func webView(_ webView: WKWebView,
                 didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        guard (error as? URLError)?.code != .cancelled else { return }
        showWebFailure()
    }
}
