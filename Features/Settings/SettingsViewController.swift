import UIKit

/// 设置。
///
/// 分成三组:**账号**、**内容与隐私**、**关于**。
/// 分组的意义不只是好看——「清除缓存」和「退出登录」挨在一起时,
/// 误触退出登录的概率会明显变高。
final class SettingsViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()

    private var accountSection: MenuListView?
    private var teenSection: MenuListView?
    private var aboutSection: MenuListView?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "设置"
        setupUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshAccountSection()
    }

    // MARK: - 构建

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

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor,
                                                  constant: Theme.Metric.horizontalInset),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor,
                                                   constant: -Theme.Metric.horizontalInset)
        ])

        buildAccountSection()
        buildContentSection()
        buildAboutSection()
    }

    private func buildAccountSection() {
        let list = MenuListView(items: [
            .init(title: "账号安全"),
            .init(title: "修改登录密码"),
            .init(title: "青少年模式"),
            .init(title: "注销账号"),
            .init(title: "退出登录", isDestructive: true, showsChevron: false)
        ])
        list.onSelect = { [weak self] index in
            self?.handleAccountTap(index)
        }
        accountSection = list
        contentStack.addArrangedSubview(list)
    }

    private func buildContentSection() {
        let list = MenuListView(items: [
            .init(title: "隐私设置"),
            .init(title: "黑名单"),
            .init(title: "帮助与反馈"),
            .init(title: "清除缓存", value: "图片缓存"),
            .init(title: "权限管理"),
            .init(title: "消息通知")
        ])
        list.onSelect = { [weak self] index in
            self?.handleContentTap(index)
        }
        teenSection = list
        contentStack.addArrangedSubview(list)
    }

    private func buildAboutSection() {
        let list = MenuListView(items: [
            .init(title: "版本", value: "\(AppConfig.version)(\(AppConfig.build))"),
            .init(title: "检查更新"),
            .init(title: "接口自检", value: "调试用"),
            .init(title: "关于我们")
        ])
        list.onSelect = { [weak self] index in
            switch index {
            case 0, 1:
                self?.navigationController?.pushViewController(AppUpdateViewController(), animated: true)
            case 2:
                self?.navigationController?.pushViewController(DebugConsoleViewController(), animated: true)
            case 3:
                self?.navigationController?.pushViewController(AboutViewController(), animated: true)
            default:
                break
            }
        }
        aboutSection = list
        contentStack.addArrangedSubview(list)
    }

    /// 未登录时把账号相关的行隐藏掉,避免点了才提示「请先登录」
    private func refreshAccountSection() {
        let loggedIn = AuthManager.shared.isLoggedIn
        accountSection?.isHidden = !loggedIn
    }

    // MARK: - 交互

    private func handleAccountTap(_ index: Int) {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }

        switch index {
        case 0:
            navigationController?.pushViewController(AccountSafeViewController(), animated: true)
        case 1:
            navigationController?.pushViewController(ModifyPasswordViewController(), animated: true)
        case 2:
            navigationController?.pushViewController(TeenModeViewController(), animated: true)
        case 3:
            navigationController?.pushViewController(AccountDeletionViewController(), animated: true)
        case 4:
            confirmLogout()
        default:
            break
        }
    }

    private func handleContentTap(_ index: Int) {
        switch index {
        case 0:
            navigationController?.pushViewController(PrivacySettingsViewController(), animated: true)
        case 1:
            navigationController?.pushViewController(BlacklistViewController(), animated: true)
        case 2:
            navigationController?.pushViewController(HelpViewController(), animated: true)
        case 3:
            clearCache()
        case 4:
            navigationController?.pushViewController(PermissionSettingsViewController(), animated: true)
        case 5:
            openSystemNotificationSettings()
        default:
            break
        }
    }

    /// 安卓 `MessageNotificationActivity` 只是打开系统通知设置页;iOS 做同样的事。
    private func openSystemNotificationSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func clearCache() {
        ImageLoader.shared.clearCache()
        showToast("缓存已清除")
    }

    private func confirmLogout() {
        let alert = UIAlertController(title: "退出登录",
                                      message: "退出后需要重新登录才能进入直播间与充值。",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "退出", style: .destructive) { [weak self] _ in
            AuthManager.shared.signOut()
            DeepLinkCenter.shared.clear()

            // 退到根控制器,避免返回栈里还留着需要登录的页面
            self?.navigationController?.popToRootViewController(animated: true)
            self?.tabBarController?.selectedIndex = 0
        })
        present(alert, animated: true)
    }
}

// MARK: - 修改密码

/// 修改登录密码。
///
/// 后端 `user/changePwd` 的参数:
/// `type`(1 用旧密码验证 / 2 用手机号验证)、`oldPwd`、`newPwd`、`confirmNewPwd`。
/// 这里只做 type = 1(旧密码验证)—— 手机号验证路径需要短信流程,放到后续版本。
final class ModifyPasswordViewController: BaseViewController {

    private let oldField = UITextField()
    private let newField = UITextField()
    private let confirmField = UITextField()
    private let submitButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "修改登录密码"
        setupUI()
    }

    private func setupUI() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])

        configure(oldField, placeholder: "当前密码")
        configure(newField, placeholder: "新密码(6~20 位)")
        configure(confirmField, placeholder: "确认新密码")

        stack.addArrangedSubview(oldField)
        stack.addArrangedSubview(newField)
        stack.addArrangedSubview(confirmField)

        submitButton.setTitle("保存", for: .normal)
        submitButton.titleLabel?.font = Theme.Font.title
        submitButton.setTitleColor(.white, for: .normal)
        submitButton.backgroundColor = Theme.Color.brand
        submitButton.layer.cornerRadius = 24
        submitButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        submitButton.addTarget(self, action: #selector(submit), for: .touchUpInside)
        stack.addArrangedSubview(submitButton)

        let hint = UILabel()
        hint.font = Theme.Font.caption
        hint.textColor = Theme.Color.textTertiary
        hint.numberOfLines = 0
        hint.text = "密码规则以服务端为准,客户端只做基本校验。"
        stack.addArrangedSubview(hint)
    }

    private func configure(_ field: UITextField, placeholder: String) {
        field.isSecureTextEntry = true
        field.font = Theme.Font.body
        field.textColor = Theme.Color.textPrimary
        field.backgroundColor = Theme.Color.surface
        field.layer.cornerRadius = Theme.Metric.cornerMedium
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        field.leftViewMode = .always
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.heightAnchor.constraint(equalToConstant: 48).isActive = true
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
    }

    @objc private func submit() {
        view.endEditing(true)

        let old = oldField.text ?? ""
        let new = newField.text ?? ""
        let confirm = confirmField.text ?? ""

        if let problem = PasswordValidator.validate(new: new, confirm: confirm, old: old) {
            showToast(problem.message)
            return
        }
        guard !old.isEmpty else {
            showToast("请输入当前密码")
            return
        }

        showLoading("保存中")
        Task {
            do {
                try await APIClient.shared.requestVoid(
                    Endpoint(
                        path: API.Account.changePwd,
                        parameters: Endpoint.params(
                            ("type", 1),
                            ("oldPwd", old),
                            ("newPwd", new),
                            ("confirmNewPwd", confirm)
                        )
                    )
                )
                await MainActor.run {
                    hideLoading()
                    showToast("密码已修改")
                    navigationController?.popViewController(animated: true)
                }
            } catch {
                await MainActor.run {
                    hideLoading()
                    showError(error)
                }
            }
        }
    }
}

// MARK: - 青少年模式

/// 青少年模式。
///
/// 三个后端接口:`openTeenager`(设置密码开启)、`closeTeenager`(校验密码关闭)、
/// `verifyTeenager`(仅校验)。
///
/// 国内合规要求:开启后限制充值、打赏、私信与夜间使用时长。
/// 客户端这里只负责开关与密码,具体的功能限制由服务端按 `is_teenager` 字段下发。
final class TeenModeViewController: BaseViewController {

    private let passwordField = UITextField()
    private let openButton = UIButton(type: .system)
    private let closeButton = UIButton(type: .system)
    private let descriptionLabel = UILabel()
    private let statusLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "青少年模式"
        setupUI()
        loadStatus()
    }

    private func loadStatus() {
        Task {
            do {
                let on = try await UserExtendService.isTeenager()
                await MainActor.run {
                    self.statusLabel.text = "当前状态：\(on ? "已开启" : "未开启")"
                }
            } catch {
                await MainActor.run {
                    self.statusLabel.text = "当前状态：读取失败"
                }
            }
        }
    }

    private func setupUI() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])

        descriptionLabel.font = Theme.Font.footnote
        descriptionLabel.textColor = Theme.Color.textSecondary
        descriptionLabel.numberOfLines = 0
        descriptionLabel.text = """
        开启青少年模式后,将限制充值、打赏、私信与夜间使用时长。
        请设置 4~6 位数字密码,关闭时需要输入同一密码。
        """
        stack.addArrangedSubview(descriptionLabel)

        statusLabel.font = Theme.Font.bodyMedium
        statusLabel.textColor = Theme.Color.textPrimary
        statusLabel.text = "当前状态：读取中…"
        stack.addArrangedSubview(statusLabel)

        passwordField.isSecureTextEntry = true
        passwordField.keyboardType = .numberPad
        passwordField.font = Theme.Font.body
        passwordField.textColor = Theme.Color.textPrimary
        passwordField.backgroundColor = Theme.Color.surface
        passwordField.layer.cornerRadius = Theme.Metric.cornerMedium
        passwordField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        passwordField.leftViewMode = .always
        passwordField.heightAnchor.constraint(equalToConstant: 48).isActive = true
        passwordField.attributedPlaceholder = NSAttributedString(
            string: "4~6 位数字密码",
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
        stack.addArrangedSubview(passwordField)

        style(openButton, title: "开启青少年模式", filled: true)
        openButton.addTarget(self, action: #selector(openTapped), for: .touchUpInside)
        stack.addArrangedSubview(openButton)

        style(closeButton, title: "关闭青少年模式", filled: false)
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        stack.addArrangedSubview(closeButton)
    }

    private func style(_ button: UIButton, title: String, filled: Bool) {
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.title
        button.setTitleColor(filled ? .white : Theme.Color.textPrimary, for: .normal)
        button.backgroundColor = filled ? Theme.Color.brand : Theme.Color.surface
        button.layer.cornerRadius = 24
        button.heightAnchor.constraint(equalToConstant: 48).isActive = true
    }

    @objc private func openTapped() {
        submit(path: API.Account.openTeenager, successText: "青少年模式已开启")
    }

    @objc private func closeTapped() {
        submit(path: API.Account.closeTeenager, successText: "青少年模式已关闭")
    }

    private func submit(path: String, successText: String) {
        view.endEditing(true)

        let password = passwordField.text ?? ""
        if let problem = PasswordValidator.validateTeenagerPassword(password) {
            showToast(problem.message)
            return
        }

        showLoading()
        Task {
            do {
                try await APIClient.shared.requestVoid(
                    Endpoint(path: path, parameters: Endpoint.params(("password", password)))
                )
                await MainActor.run {
                    hideLoading()
                    showToast(successText)
                    passwordField.text = ""
                    loadStatus()
                }
            } catch {
                await MainActor.run {
                    hideLoading()
                    showError(error)
                }
            }
        }
    }
}
