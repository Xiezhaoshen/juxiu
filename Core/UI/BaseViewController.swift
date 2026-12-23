import UIKit

/// 所有页面的根类。
///
/// 只做三件事:主题、导航栏外观、loading/toast 的统一入口。
/// 刻意不引入 BasePresenter/BaseView 那套(MVP),Android 端 264 个类继承 MVP 基类
/// 却仍然在 `BaseRoomView` 里写出 2700 行的 God View,说明基类并不解决问题。
class BaseViewController: UIViewController {

    private lazy var loadingView = LoadingView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.Color.background
        configureNavigationBar()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        .lightContent
    }

    private func configureNavigationBar() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = Theme.Color.background
        appearance.shadowColor = .clear
        appearance.titleTextAttributes = [
            .foregroundColor: Theme.Color.textPrimary,
            .font: Theme.Font.title
        ]
        appearance.largeTitleTextAttributes = [
            .foregroundColor: Theme.Color.textPrimary
        ]

        navigationController?.navigationBar.standardAppearance = appearance
        navigationController?.navigationBar.scrollEdgeAppearance = appearance
        navigationController?.navigationBar.compactAppearance = appearance
        navigationController?.navigationBar.tintColor = Theme.Color.textPrimary
        // 首页没有标题,从首页 push 出去的页面返回按钮会显示系统英文 "Back"。
        // 统一成中文,避免截图/真机出现中英混排。
        navigationItem.backButtonTitle = "返回"
    }

    // MARK: - 统一反馈

    func showLoading(_ message: String? = nil) {
        loadingView.show(in: view, message: message)
    }

    func hideLoading() {
        loadingView.hide()
    }

    func showError(_ error: Error) {
        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        guard !message.isEmpty else { return }
        showToast(message)
    }

    func showToast(_ message: String) {
        let label = UILabel()
        label.text = message
        label.numberOfLines = 0
        label.textAlignment = .center
        label.font = Theme.Font.footnote
        label.textColor = .white
        label.backgroundColor = Theme.Color.surfaceElevated
        label.layer.cornerRadius = Theme.Metric.cornerMedium
        label.layer.masksToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false

        let container = UIView()
        container.backgroundColor = .clear
        container.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)

        view.addSubview(container)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: container.topAnchor, constant: 10),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -10),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            container.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            container.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            container.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, multiplier: 0.8)
        ])

        container.alpha = 0
        UIView.animate(withDuration: 0.18, animations: {
            container.alpha = 1
        }, completion: { _ in
            UIView.animate(withDuration: 0.25, delay: 1.6, options: [], animations: {
                container.alpha = 0
            }, completion: { _ in
                container.removeFromSuperview()
            })
        })
    }

    deinit {
        Log.debug("deinit \(type(of: self))")
    }
}

// MARK: - Loading

private final class LoadingView {

    private let container = UIView()
    private let spinner = UIActivityIndicatorView(style: .large)
    private let label = UILabel()

    init() {
        container.backgroundColor = Theme.Color.scrim(0.35)
        container.isHidden = true
        container.translatesAutoresizingMaskIntoConstraints = false

        let box = UIView()
        box.backgroundColor = Theme.Color.surfaceElevated
        box.layer.cornerRadius = Theme.Metric.cornerMedium
        box.translatesAutoresizingMaskIntoConstraints = false

        spinner.color = Theme.Color.textPrimary
        spinner.startAnimating()
        spinner.translatesAutoresizingMaskIntoConstraints = false

        label.font = Theme.Font.footnote
        label.textColor = Theme.Color.textSecondary
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false

        box.addSubview(spinner)
        box.addSubview(label)
        container.addSubview(box)

        NSLayoutConstraint.activate([
            box.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            box.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            box.widthAnchor.constraint(greaterThanOrEqualToConstant: 96),

            spinner.topAnchor.constraint(equalTo: box.topAnchor, constant: 18),
            spinner.centerXAnchor.constraint(equalTo: box.centerXAnchor),

            label.topAnchor.constraint(equalTo: spinner.bottomAnchor, constant: 8),
            label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -16),
            label.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -14)
        ])
    }

    func show(in host: UIView, message: String?) {
        if container.superview == nil {
            host.addSubview(container)
            NSLayoutConstraint.activate([
                container.topAnchor.constraint(equalTo: host.topAnchor),
                container.leadingAnchor.constraint(equalTo: host.leadingAnchor),
                container.trailingAnchor.constraint(equalTo: host.trailingAnchor),
                container.bottomAnchor.constraint(equalTo: host.bottomAnchor)
            ])
        }
        label.text = message
        label.isHidden = (message?.isEmpty ?? true)
        container.isHidden = false
        host.bringSubviewToFront(container)
    }

    func hide() {
        container.isHidden = true
    }
}
