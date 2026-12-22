import UIKit

/// 关于我们(安卓 `AboutUsActivity`)。
final class AboutViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "关于我们"
        setupUI()
    }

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
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 24),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor,
                                                  constant: Theme.Metric.horizontalInset),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor,
                                                   constant: -Theme.Metric.horizontalInset)
        ])

        let nameLabel = UILabel()
        nameLabel.text = "炬秀直播"
        nameLabel.font = UIFont.systemFont(ofSize: 26, weight: .heavy)
        nameLabel.textColor = Theme.Color.brand
        nameLabel.textAlignment = .center
        contentStack.addArrangedSubview(nameLabel)

        let versionLabel = UILabel()
        versionLabel.text = "版本 \(AppConfig.version)(\(AppConfig.build))"
        versionLabel.font = Theme.Font.caption
        versionLabel.textColor = Theme.Color.textTertiary
        versionLabel.textAlignment = .center
        contentStack.addArrangedSubview(versionLabel)

        let list = MenuListView(items: [
            .init(title: "用户协议"),
            .init(title: "隐私政策"),
            .init(title: "平台教学"),
            .init(title: "联系我们")
        ])
        list.onSelect = { [weak self] index in
            guard let self else { return }
            switch index {
            case 0:
                self.navigationController?.pushViewController(
                    AgreementWebViewController(configName: "registrationAgreement", title: "用户协议"),
                    animated: true
                )
            case 1:
                self.navigationController?.pushViewController(
                    AgreementWebViewController(configName: "privacyAgreement", title: "隐私政策"),
                    animated: true
                )
            case 2:
                self.navigationController?.pushViewController(
                    PlatformTeachingViewController(),
                    animated: true
                )
            case 3:
                self.navigationController?.pushViewController(
                    ContactUsViewController(),
                    animated: true
                )
            default:
                break
            }
        }
        contentStack.addArrangedSubview(list)

        let tip = UILabel()
        tip.text = "本应用为直播与语聊社区。使用前请阅读并同意用户协议与隐私政策。"
        tip.font = Theme.Font.caption
        tip.textColor = Theme.Color.textTertiary
        tip.numberOfLines = 0
        tip.textAlignment = .center
        contentStack.addArrangedSubview(tip)
    }
}
