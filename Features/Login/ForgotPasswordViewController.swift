import UIKit

/// 忘记密码(`user/forgetPwd`)。
///
/// 流程对齐安卓 `ForgetPasswordActivity`:手机号 → 验证码 → 新密码。
final class ForgotPasswordViewController: BaseViewController {

    private let mobileField = UITextField()
    private let codeField = UITextField()
    private let passwordField = UITextField()
    private let confirmField = UITextField()
    private let sendCodeButton = UIButton(type: .system)
    private let submitButton = UIButton(type: .system)

    private var countdown = 0
    private var timer: Timer?
    private var isSending = false
    private var isSubmitting = false

    deinit {
        timer?.invalidate()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "忘记密码"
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
        configure(passwordField, placeholder: "新密码（6~20 位）", keyboard: .default, secure: true)
        configure(confirmField, placeholder: "确认新密码", keyboard: .default, secure: true)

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
        stack.addArrangedSubview(confirmField)

        submitButton.setTitle("重置密码", for: .normal)
        submitButton.titleLabel?.font = Theme.Font.title
        submitButton.setTitleColor(.white, for: .normal)
        submitButton.backgroundColor = Theme.Color.brand
        submitButton.layer.cornerRadius = 24
        submitButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        submitButton.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)
        stack.addArrangedSubview(submitButton)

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
                try await LoginService.sendSmsCode(mobile: mobile, event: .forget)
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

    @objc private func submitTapped() {
        guard !isSubmitting else { return }
        view.endEditing(true)
        let mobile = (mobileField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let code = (codeField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let password = passwordField.text ?? ""
        let confirm = confirmField.text ?? ""

        guard PasswordValidator.isPlausibleMobile(mobile) else {
            showToast("请输入正确的手机号")
            return
        }
        guard !code.isEmpty else {
            showToast("请输入验证码")
            return
        }
        if let problem = PasswordValidator.validate(new: password, confirm: confirm) {
            showToast(problem.message)
            return
        }

        isSubmitting = true
        submitButton.isEnabled = false
        showLoading("重置中")
        Task {
            do {
                try await UserExtendService.resetPassword(mobile: mobile,
                                                          captcha: code,
                                                          password: password)
                await MainActor.run {
                    self.isSubmitting = false
                    self.submitButton.isEnabled = true
                    self.hideLoading()
                    self.showToast("密码已重置，请使用新密码登录")
                    self.navigationController?.popViewController(animated: true)
                }
            } catch {
                await MainActor.run {
                    self.isSubmitting = false
                    self.submitButton.isEnabled = true
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }
}
