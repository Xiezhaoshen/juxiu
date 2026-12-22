import UIKit

/// 注册表单校验(纯逻辑,便于单测)。
enum RegisterFormValidator {

    static func validate(mobile: String,
                         code: String,
                         password: String,
                         agreed: Bool) -> String? {
        let phone = mobile.trimmingCharacters(in: .whitespacesAndNewlines)
        let captcha = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if !PasswordValidator.isPlausibleMobile(phone) { return "请输入正确的手机号" }
        if captcha.isEmpty { return "请输入验证码" }
        if let problem = PasswordValidator.validate(new: password, confirm: password) {
            return problem.message
        }
        if !agreed { return "请先阅读并同意用户协议与隐私政策" }
        return nil
    }
}

/// 注册页。对应 Android `RegisterActivity`:
/// 手机号 → 验证码 → 密码 → 邀请码(可选) → 注册。
/// 注册成功后进入资料完善页(`ProfileSetupViewController`)。
final class RegisterViewController: BaseViewController {

    private let mobileField = UITextField()
    private let codeField = UITextField()
    private let passwordField = UITextField()
    private let inviteField = UITextField()
    private let sendCodeButton = UIButton(type: .system)
    private let registerButton = UIButton(type: .system)
    private let agreeSwitch = UISwitch()
    private let agreementButton = UIButton(type: .system)
    private let privacyButton = UIButton(type: .system)

    private var countdown = 0
    private var timer: Timer?
    private var isSending = false
    private var isSubmitting = false

    deinit {
        timer?.invalidate()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "注册"
        setupUI()
        updateSendButton()
    }

    private func setupUI() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        configure(mobileField, placeholder: "手机号", keyboard: .phonePad)
        configure(codeField, placeholder: "验证码", keyboard: .numberPad)
        configure(passwordField, placeholder: "密码（6~20 位）", keyboard: .default, secure: true)
        configure(inviteField, placeholder: "邀请码（可选）", keyboard: .default)

        sendCodeButton.setTitle("获取验证码", for: .normal)
        sendCodeButton.titleLabel?.font = Theme.Font.footnote
        sendCodeButton.setTitleColor(Theme.Color.brand, for: .normal)
        sendCodeButton.layer.borderWidth = 1
        sendCodeButton.layer.borderColor = Theme.Color.brand.cgColor
        sendCodeButton.layer.cornerRadius = Theme.Metric.cornerMedium
        sendCodeButton.widthAnchor.constraint(equalToConstant: 108).isActive = true
        sendCodeButton.addTarget(self, action: #selector(sendCodeTapped), for: .touchUpInside)

        let mobileRow = UIStackView(arrangedSubviews: [mobileField, sendCodeButton])
        mobileRow.axis = .horizontal
        mobileRow.spacing = 8
        stack.addArrangedSubview(mobileRow)
        stack.addArrangedSubview(codeField)
        stack.addArrangedSubview(passwordField)
        stack.addArrangedSubview(inviteField)

        agreeSwitch.isOn = false
        agreeSwitch.onTintColor = Theme.Color.brand
        agreementButton.setTitle("《用户协议》", for: .normal)
        agreementButton.titleLabel?.font = Theme.Font.footnote
        agreementButton.setTitleColor(Theme.Color.brand, for: .normal)
        agreementButton.addTarget(self, action: #selector(agreementTapped), for: .touchUpInside)
        privacyButton.setTitle("《隐私政策》", for: .normal)
        privacyButton.titleLabel?.font = Theme.Font.footnote
        privacyButton.setTitleColor(Theme.Color.brand, for: .normal)
        privacyButton.addTarget(self, action: #selector(privacyTapped), for: .touchUpInside)

        let agreementRow = UIStackView(arrangedSubviews: [agreeSwitch, agreementButton, privacyButton])
        agreementRow.axis = .horizontal
        agreementRow.alignment = .center
        agreementRow.spacing = 4
        stack.addArrangedSubview(agreementRow)

        registerButton.setTitle("注册", for: .normal)
        registerButton.titleLabel?.font = Theme.Font.title
        registerButton.setTitleColor(.white, for: .normal)
        registerButton.backgroundColor = Theme.Color.brand
        registerButton.layer.cornerRadius = 24
        registerButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        registerButton.addTarget(self, action: #selector(registerTapped), for: .touchUpInside)
        stack.addArrangedSubview(registerButton)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])
    }

    private func configure(_ field: UITextField,
                           placeholder: String,
                           keyboard: UIKeyboardType,
                           secure: Bool = false) {
        field.font = Theme.Font.body
        field.textColor = Theme.Color.textPrimary
        field.backgroundColor = Theme.Color.surface
        field.layer.cornerRadius = Theme.Metric.cornerMedium
        field.keyboardType = keyboard
        field.isSecureTextEntry = secure
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        field.leftViewMode = .always
        field.heightAnchor.constraint(equalToConstant: 48).isActive = true
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
    }

    @objc private func sendCodeTapped() {
        guard !isSending else { return }
        let mobile = (mobileField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard PasswordValidator.isPlausibleMobile(mobile) else {
            showToast("请输入正确的手机号")
            return
        }
        isSending = true
        updateSendButton()
        Task {
            do {
                try await LoginService.sendSmsCode(mobile: mobile, event: .register)
                await MainActor.run {
                    self.isSending = false
                    self.countdown = 60
                    self.updateSendButton()
                    self.startTimer()
                    self.showToast("验证码已发送")
                }
            } catch {
                await MainActor.run {
                    self.isSending = false
                    self.updateSendButton()
                    self.showError(error)
                }
            }
        }
    }

    private func startTimer() {
        timer?.invalidate()
        let newTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.countdown -= 1
            if self.countdown <= 0 {
                self.timer?.invalidate()
                self.timer = nil
            }
            self.updateSendButton()
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private func updateSendButton() {
        if countdown > 0 {
            sendCodeButton.setTitle("\(countdown)s", for: .normal)
            sendCodeButton.isEnabled = false
            sendCodeButton.alpha = 0.6
        } else if isSending {
            sendCodeButton.setTitle("发送中…", for: .normal)
            sendCodeButton.isEnabled = false
            sendCodeButton.alpha = 0.6
        } else {
            sendCodeButton.setTitle("获取验证码", for: .normal)
            sendCodeButton.isEnabled = true
            sendCodeButton.alpha = 1
        }
    }

    @objc private func agreementTapped() {
        navigationController?.pushViewController(
            AgreementWebViewController(configName: "registrationAgreement", title: "用户协议"),
            animated: true
        )
    }

    @objc private func privacyTapped() {
        navigationController?.pushViewController(
            AgreementWebViewController(configName: "privacyAgreement", title: "隐私政策"),
            animated: true
        )
    }

    @objc private func registerTapped() {
        guard !isSubmitting else { return }
        view.endEditing(true)
        let mobile = (mobileField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let code = (codeField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let password = passwordField.text ?? ""
        let invite = (inviteField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        if let problem = RegisterFormValidator.validate(mobile: mobile,
                                                        code: code,
                                                        password: password,
                                                        agreed: agreeSwitch.isOn) {
            showToast(problem)
            return
        }

        isSubmitting = true
        registerButton.isEnabled = false
        showLoading("注册中")
        Task {
            do {
                let result = try await LoginService.register(mobile: mobile,
                                                             captcha: code,
                                                             password: password,
                                                             inviteCode: invite)
                guard !result.resolvedToken.isEmpty else {
                    await MainActor.run {
                        self.isSubmitting = false
                        self.registerButton.isEnabled = true
                        self.hideLoading()
                        self.showToast("注册成功但未返回登录态，请直接登录")
                    }
                    return
                }
                await LoginService.completeSignIn(result)
                await MainActor.run {
                    self.isSubmitting = false
                    self.registerButton.isEnabled = true
                    self.hideLoading()
                    let setup = ProfileSetupViewController()
                    setup.hidesBottomBarWhenPushed = true
                    self.navigationController?.pushViewController(setup, animated: true)
                }
            } catch {
                await MainActor.run {
                    self.isSubmitting = false
                    self.registerButton.isEnabled = true
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }
}
