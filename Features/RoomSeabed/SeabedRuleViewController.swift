import UIKit
import WebKit

/// 活动规则页。`config(protocol, seabedMessage)` 的值可能是 H5 链接、
/// HTML 片段或纯文本，三种都兼容。
final class SeabedRuleViewController: BaseViewController {

    private let content: String
    private let webView = WKWebView()
    private let textView = UITextView()

    init(content: String) {
        self.content = content
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "活动规则"
        setup()
        loadContent()
    }

    private func setup() {
        webView.isHidden = true
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)

        textView.isEditable = false
        textView.isSelectable = true
        textView.backgroundColor = .clear
        textView.textColor = Theme.Color.textPrimary
        textView.font = Theme.Font.body
        textView.textContainerInset = UIEdgeInsets(top: 16, left: 16, bottom: 24, right: 16)
        textView.isHidden = true
        textView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(textView)

        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            textView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            textView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func loadContent() {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            webView.isHidden = false
            webView.load(URLRequest(url: url))
            return
        }

        if trimmed.contains("<") {
            webView.isHidden = false
            webView.loadHTMLString(trimmed, baseURL: nil)
            return
        }

        textView.isHidden = false
        textView.text = trimmed
    }
}
