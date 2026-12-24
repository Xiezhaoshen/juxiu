import UIKit
import WebKit

/// 榜单规则(安卓 `RankingTipsActivity`)。
///
/// 四个 tab 分别拉 `config/queryConfig?configGroup=protocol&configName=...` 的
/// HTML 片段:wealthRank / charmRank / cycleRank / unionRank。
final class RankingRulesViewController: BaseViewController {

    private let tabControl = UISegmentedControl(items: RankingRuleKind.allCases.map(\.title))
    private let webView = WKWebView()
    private let emptyLabel = UILabel()
    private var kind: RankingRuleKind = .wealth
    private var requestId = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "榜单规则"
        setupUI()
        load()
    }

    private func setupUI() {
        tabControl.selectedSegmentIndex = 0
        tabControl.selectedSegmentTintColor = Theme.Color.brand
        tabControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        tabControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        tabControl.addTarget(self, action: #selector(tabChanged), for: .valueChanged)
        tabControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tabControl)

        webView.backgroundColor = Theme.Color.background
        webView.isOpaque = false
        webView.scrollView.backgroundColor = Theme.Color.background
        webView.isHidden = true
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            tabControl.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            tabControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            tabControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            tabControl.heightAnchor.constraint(equalToConstant: 32),

            webView.topAnchor.constraint(equalTo: tabControl.bottomAnchor, constant: 12),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    @objc private func tabChanged() {
        let kinds = RankingRuleKind.allCases
        guard kinds.indices.contains(tabControl.selectedSegmentIndex) else { return }
        kind = kinds[tabControl.selectedSegmentIndex]
        load()
    }

    private func load() {
        requestId += 1
        let current = requestId
        let target = kind
        webView.isHidden = true
        emptyLabel.text = "加载中…"
        emptyLabel.isHidden = false

        let endpoint = Endpoint(
            path: API.Config.query,
            method: .get,
            parameters: Endpoint.params(
                ("configGroup", target.parameters["configGroup"]),
                ("configName", target.parameters["configName"])
            ),
            requiresAuth: false
        )
        Task {
            do {
                let raw = try await APIClient.shared.request(endpoint, as: JSONObject.self)
                let html = (raw.string("configValue") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                await MainActor.run {
                    guard current == self.requestId else { return }
                    guard !html.isEmpty else {
                        self.emptyLabel.text = "暂无规则"
                        self.emptyLabel.isHidden = false
                        return
                    }
                    self.emptyLabel.isHidden = true
                    self.webView.isHidden = false
                    if html.hasPrefix("http"), let url = URL(string: html) {
                        self.webView.load(URLRequest(url: url))
                    } else {
                        self.webView.loadHTMLString(Self.styledHTML(html), baseURL: nil)
                    }
                }
            } catch {
                await MainActor.run {
                    guard current == self.requestId else { return }
                    self.emptyLabel.text = (error as? LocalizedError)?.errorDescription ?? "加载失败"
                    self.emptyLabel.isHidden = false
                }
            }
        }
    }

    private static func styledHTML(_ body: String) -> String {
        """
        <html><head><meta name="viewport" content="width=device-width, initial-scale=1.0">
        <style>
        body { background: #0F0F11; color: #DBDBDB; font-size: 15px; line-height: 1.7; padding: 16px; margin: 0; }
        img { max-width: 100%; height: auto; }
        a { color: #9CFDDC; }
        </style></head><body>\(body)</body></html>
        """
    }
}
