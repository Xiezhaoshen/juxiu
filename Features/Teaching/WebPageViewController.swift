import UIKit
import WebKit

/// 通用内嵌网页(对应 Android `WebViewActivity`)。
///
/// 首页轮播等运营位会下发一个纯 URL,用这个页面打开即可。
final class WebPageViewController: BaseViewController {

    private let url: URL
    private let pageTitle: String
    private let webView = WKWebView()

    init(url: URL, title: String = "") {
        self.url = url
        self.pageTitle = title
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = pageTitle.isEmpty ? "详情" : pageTitle
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        webView.load(URLRequest(url: url))
    }
}
