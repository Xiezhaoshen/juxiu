import UIKit

/// 权限管理(安卓 `PermissionManagerActivity`)。
///
/// iOS 不允许应用直接改权限，这里展示需要授权的能力，并跳转系统设置。
final class PermissionSettingsViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "权限管理"
        setupUI()
    }

    private func setupUI() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor,
                                                  constant: Theme.Metric.horizontalInset),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor,
                                                   constant: -Theme.Metric.horizontalInset)
        ])

        let tip = UILabel()
        tip.text = "开播、语音房、私信图片与同城内容需要以下权限。iOS 不允许应用自行修改，请在系统设置中调整。"
        tip.font = Theme.Font.footnote
        tip.textColor = Theme.Color.textSecondary
        tip.numberOfLines = 0
        contentStack.addArrangedSubview(tip)

        let list = MenuListView(items: [
            .init(title: "相机", value: "开播 / 视频通话"),
            .init(title: "麦克风", value: "语音房 / 语音通话"),
            .init(title: "相册", value: "头像 / 动态图片与视频"),
            .init(title: "定位", value: "动态位置 / 同城"),
            .init(title: "通知", value: "消息推送")
        ])
        list.onSelect = { [weak self] _ in
            self?.openAppSettings()
        }
        contentStack.addArrangedSubview(list)

        let button = UIButton(type: .system)
        button.setTitle("打开系统设置", for: .normal)
        button.titleLabel?.font = Theme.Font.title
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = Theme.Color.brand
        button.layer.cornerRadius = 24
        button.heightAnchor.constraint(equalToConstant: 48).isActive = true
        button.addTarget(self, action: #selector(openAppSettings), for: .touchUpInside)
        contentStack.addArrangedSubview(button)
    }

    @objc private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
