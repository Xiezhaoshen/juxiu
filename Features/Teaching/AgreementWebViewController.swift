import UIKit
import WebKit

/// 协议 / 规则网页(用户注册协议、隐私政策等)。
///
/// 对应 Android `AgreementUtils.getConfig`:读取
/// `config/queryConfig?configGroup=protocol&configName=<name>` 后打开 WebView。
enum AgreementConfigService {

    static func fetch(configName: String,
                      fallbackTitle: String) async throws -> (url: URL, title: String) {
        let raw = try await APIClient.shared.requestOptional(
            Endpoint(
                path: API.Teaching.config,
                method: .get,
                parameters: Endpoint.params(
                    ("configGroup", "protocol"),
                    ("configName", configName)
                ),
                requiresAuth: false
            ),
            as: JSONObject.self
        )
        guard let raw, !raw.isEmpty else {
            throw APIError.business(code: -1, message: "\(fallbackTitle)暂未配置")
        }
        guard let config = PlatformTeachingConfig(raw) else {
            throw APIError.business(code: -1, message: "\(fallbackTitle)地址配置无效")
        }
        let title = raw.string("title") ?? fallbackTitle
        return (config.url, title)
    }
}

/// 通用协议网页。
final class AgreementWebViewController: BaseViewController {

    private let configName: String
    private let fallbackTitle: String
    private let webView = WKWebView()
    private let messageLabel = UILabel()
    private let retryButton = UIButton(type: .system)
    private var isLoading = false

    init(configName: String, title: String) {
        self.configName = configName
        self.fallbackTitle = title
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        Task { await load() }
    }

    private func setupUI() {
        webView.navigationDelegate = self
        webView.isHidden = true
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)

        messageLabel.text = "正在加载…"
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
            messageLabel.text = "正在加载…"
            messageLabel.isHidden = false
            retryButton.isHidden = true
        }
        do {
            let config = try await AgreementConfigService.fetch(configName: configName,
                                                                fallbackTitle: fallbackTitle)
            await MainActor.run {
                self.isLoading = false
                self.title = config.title
                self.webView.isHidden = false
                self.messageLabel.isHidden = true
                self.webView.load(URLRequest(url: config.url))
            }
        } catch {
            await MainActor.run {
                self.isLoading = false
                self.webView.isHidden = true
                self.messageLabel.text = "加载失败，请稍后重试"
                self.messageLabel.isHidden = false
                self.retryButton.isHidden = false
            }
        }
    }
}

extension AgreementWebViewController: WKNavigationDelegate {

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.isHidden = false
    }
}
