import UIKit

/// 检查更新。
///
/// 安卓 `SettingActivity` 的「检查更新」走 `app/version/queryLastVersion`,
/// 参数 `type=1`。iOS 端这里按时查询 `type=2`,以后端 `VersionVO` 的
/// `name / version / content / musted / url` 为准。
final class AppUpdateViewController: BaseViewController {

    private let currentLabel = UILabel()
    private let titleLabel = UILabel()
    private let contentLabel = UILabel()
    private let forceLabel = UILabel()
    private let actionButton = UIButton(type: .system)

    private var info: AppVersionInfo?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "检查更新"
        setupUI()
        Task { await load() }
    }

    private func setupUI() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 16
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        currentLabel.font = Theme.Font.footnote
        currentLabel.textColor = Theme.Color.textTertiary
        currentLabel.textAlignment = .center
        stack.addArrangedSubview(currentLabel)

        titleLabel.font = Theme.Font.headline
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        stack.addArrangedSubview(titleLabel)

        contentLabel.font = Theme.Font.body
        contentLabel.textColor = Theme.Color.textSecondary
        contentLabel.textAlignment = .center
        contentLabel.numberOfLines = 0
        stack.addArrangedSubview(contentLabel)

        forceLabel.text = "此版本为强制更新"
        forceLabel.font = Theme.Font.footnote
        forceLabel.textColor = Theme.Color.live
        forceLabel.textAlignment = .center
        forceLabel.isHidden = true
        stack.addArrangedSubview(forceLabel)

        actionButton.setTitle("前往更新", for: .normal)
        actionButton.titleLabel?.font = Theme.Font.title
        actionButton.setTitleColor(.white, for: .normal)
        actionButton.backgroundColor = Theme.Color.brand
        actionButton.layer.cornerRadius = 22
        // 这个按钮会被隐藏,高度约束不能是 required,避免与 StackView 的
        // UISV-hiding 约束冲突。
        let buttonHeight = actionButton.heightAnchor.constraint(equalToConstant: 44)
        buttonHeight.priority = .defaultHigh
        buttonHeight.isActive = true
        actionButton.isHidden = true
        actionButton.addTarget(self, action: #selector(openUpdate), for: .touchUpInside)
        stack.addArrangedSubview(actionButton)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 40),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])
    }

    private func load() async {
        showLoading("检查中")
        do {
            let result = try await SettingsExtrasService.fetchLastVersion()
            await MainActor.run {
                hideLoading()
                info = result
                render(result)
            }
        } catch {
            await MainActor.run {
                hideLoading()
                titleLabel.text = "检查更新失败"
                contentLabel.text = AppConfig.version
                contentLabel.isHidden = false
                showError(error)
            }
        }
    }

    private func render(_ info: AppVersionInfo) {
        currentLabel.text = "当前版本 \(AppConfig.version)(\(AppConfig.build))"

        guard info.isNewer(thanBuild: AppConfig.build) else {
            titleLabel.text = "已是最新版本"
            contentLabel.isHidden = true
            forceLabel.isHidden = true
            actionButton.isHidden = true
            return
        }

        titleLabel.text = "发现新版本 \(info.name)"
        contentLabel.text = info.content
        contentLabel.isHidden = info.content.isEmpty
        forceLabel.isHidden = !info.isForced
        actionButton.isHidden = false
    }

    @objc private func openUpdate() {
        guard let url = info?.updateURL else {
            showToast("更新地址无效")
            return
        }
        UIApplication.shared.open(url)
    }
}
