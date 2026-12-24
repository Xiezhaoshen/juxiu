import UIKit
import AuthenticationServices

/// 登录页。
///
/// 提供四条通道,覆盖 Android 端全部登录方式:
/// 1. 手机号 + 密码(`user/login`)
/// 2. 手机号 + 验证码(`user/loginForCaptcha`)
/// 3. Sign in with Apple(规则 4.8 强制要求)
/// 4. 微信 / QQ(依赖第三方 SDK,P1 后续接入)
///
/// 一键登录(阿里云号码认证)在 iOS 上审核较严,放到最后再评估。
final class LoginViewController: BaseViewController {

    private let mobileField = UITextField()
    private let passwordField = UITextField()
    private let loginButton = UIButton(type: .system)
    private let smsLoginButton = UIButton(type: .system)
    private let idLoginButton = UIButton(type: .system)
    private let forgotButton = UIButton(type: .system)
    private let registerButton = UIButton(type: .system)
    private let contentStack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "登录"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "跳过", style: .plain, target: self, action: #selector(skipTapped)
        )
        setupUI()
        addAppleButton()
    }

    // MARK: - UI

    private func setupUI() {
        let scrollView = UIScrollView()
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
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 36),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -36),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 24),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -24)
        ])

        let logo = UILabel()
        logo.text = "炬秀直播"
        logo.font = UIFont.systemFont(ofSize: 30, weight: .heavy)
        logo.textColor = Theme.Color.brand
        logo.textAlignment = .center
        contentStack.addArrangedSubview(logo)

        let subtitle = UILabel()
        subtitle.text = "iOS 版"
        subtitle.font = Theme.Font.caption
        subtitle.textColor = Theme.Color.textTertiary
        subtitle.textAlignment = .center
        contentStack.addArrangedSubview(subtitle)
        contentStack.setCustomSpacing(32, after: subtitle)

        configure(mobileField, placeholder: "手机号", keyboard: .phonePad)
        configure(passwordField, placeholder: "密码", keyboard: .default)
        passwordField.isSecureTextEntry = true
        contentStack.addArrangedSubview(mobileField)
        contentStack.addArrangedSubview(passwordField)

        style(loginButton, title: "登录", filled: true)
        loginButton.addTarget(self, action: #selector(passwordLoginTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(loginButton)

        style(smsLoginButton, title: "验证码登录", filled: false)
        smsLoginButton.addTarget(self, action: #selector(smsLoginTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(smsLoginButton)

        style(idLoginButton, title: "靓号登录", filled: false)
        idLoginButton.addTarget(self, action: #selector(idLoginTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(idLoginButton)

        forgotButton.setTitle("忘记密码", for: .normal)
        forgotButton.titleLabel?.font = Theme.Font.footnote
        forgotButton.setTitleColor(Theme.Color.textSecondary, for: .normal)
        forgotButton.addTarget(self, action: #selector(forgotTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(forgotButton)

        registerButton.setTitle("新用户注册", for: .normal)
        registerButton.titleLabel?.font = Theme.Font.footnote
        registerButton.setTitleColor(Theme.Color.brand, for: .normal)
        registerButton.addTarget(self, action: #selector(registerTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(registerButton)

        let hint = UILabel()
        hint.font = Theme.Font.caption
        hint.textColor = Theme.Color.textTertiary
        hint.numberOfLines = 0
        hint.text = "登录后可进入直播间、送礼与充值。\n遇到问题请到「自检」页查看接口报文。"
        contentStack.addArrangedSubview(hint)
    }

    /// Sign in with Apple 按钮。
    ///
    /// 用官方的 `ASAuthorizationAppleIDButton` 而不是自绘按钮 ——
    /// 苹果对按钮的外观、文案、圆角都有明确规定,自绘很容易被判不合规。
    private func addAppleButton() {
        let button = ASAuthorizationAppleIDButton(type: .signIn, style: .whiteOutline)
        button.cornerRadius = 24
        button.addTarget(self, action: #selector(appleTapped), for: .touchUpInside)
        button.heightAnchor.constraint(equalToConstant: 48).isActive = true
        contentStack.addArrangedSubview(button)
    }

    private func configure(_ field: UITextField, placeholder: String, keyboard: UIKeyboardType) {
        field.keyboardType = keyboard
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

    private func style(_ button: UIButton, title: String, filled: Bool) {
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.title
        button.setTitleColor(filled ? .white : Theme.Color.textPrimary, for: .normal)
        button.backgroundColor = filled ? Theme.Color.brand : Theme.Color.surface
        button.layer.cornerRadius = 24
        button.heightAnchor.constraint(equalToConstant: 48).isActive = true
    }

    // MARK: - Actions

    @objc private func passwordLoginTapped() {
        view.endEditing(true)

        let mobile = mobileField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        let password = passwordField.text ?? ""

        guard !mobile.isEmpty, !password.isEmpty else {
            showToast("请输入手机号和密码")
            return
        }

        showLoading("登录中")
        Task {
            do {
                let result = try await LoginService.login(mobile: mobile, password: password)
                await LoginService.completeSignIn(result)
                await MainActor.run {
                    hideLoading()
                    showToast("登录成功")
                    dismiss(animated: true)
                }
            } catch {
                await MainActor.run {
                    hideLoading()
                    showError(error)
                }
            }
        }
    }

    @objc private func smsLoginTapped() {
        navigationController?.pushViewController(SMSLoginViewController(), animated: true)
    }

    @objc private func idLoginTapped() {
        navigationController?.pushViewController(LoginIdViewController(), animated: true)
    }

    @objc private func forgotTapped() {
        navigationController?.pushViewController(ForgotPasswordViewController(), animated: true)
    }

    @objc private func registerTapped() {
        navigationController?.pushViewController(RegisterViewController(), animated: true)
    }

    @objc private func appleTapped() {
        showLoading("Apple 授权中")
        Task {
            do {
                let result = try await LoginService.appleLogin()
                await LoginService.completeSignIn(result)
                await MainActor.run {
                    hideLoading()
                    showToast("登录成功")
                    dismiss(animated: true)
                }
            } catch let error as AppleSignInManager.AppleSignInError {
                await MainActor.run {
                    hideLoading()
                    if case .cancelled = error { return }
                    showToast(error.localizedDescription)
                }
            } catch {
                await MainActor.run {
                    hideLoading()
                    showError(error)
                }
            }
        }
    }

    @objc private func skipTapped() {
        dismiss(animated: true)
    }
}
