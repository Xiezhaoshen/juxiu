import UIKit

/// 手机验证码修改登录密码。
///
/// 补齐安卓 `ChangePasswordActivity` 的「手机号」入口(以及
/// `MobileVerificationActivity(mType=1)`):
/// 1. `sms/aliSend` 发 `changePwd` 验证码
/// 2. `sms/checkSend` 校验验证码
/// 3. `user/changePwd(type=2)` 修改新密码
///
/// 注意:后端 `changePwd(type=2)` 本身不再校验验证码,所以客户端必须像安卓
/// 一样在提交前先调用 `checkSend`,否则这个页面就失去了手机号验证的意义。
final class PhonePasswordChangeViewController: BaseViewController {

    private let mobileField = UITextField()
    private let codeField = UITextField()
    private let newField = UITextField()
    private let confirmField = UITextField()
    private let sendCodeButton = UIButton(type: .system)
    private let submitButton = UIButton(type: .system)

    private var countdown = 0
    private var timer: Timer?
    private var isSendingCode = false
    private var isSubmitting = false

    deinit {
        timer?.invalidate()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "手机验证码修改密码"
        setupUI()
        mobileField.text = AuthManager.shared.currentUser?.mobile ?? ""
        updateSendButton()
    }

    private func setupUI() {
        let background = Theme.androidBackground()
        background.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(background)

        let card = UIView()
        card.backgroundColor = UIColor(hex: 0x0C2A1D)
        card.layer.cornerRadius = 12
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)

        configure(mobileField, placeholder: "手机号", keyboard: .phonePad)
        configure(codeField, placeholder: "短信验证码", keyboard: .numberPad)
        configure(newField, placeholder: "新密码(6~20 位)", secure: true)
        configure(confirmField, placeholder: "确认新密码", secure: true)

        sendCodeButton.setTitle("获取验证码", for: .normal)
        sendCodeButton.titleLabel?.font = Theme.Font.footnote
        sendCodeButton.setTitleColor(Theme.Color.androidAccent, for: .normal)
        sendCodeButton.layer.borderWidth = 1
        sendCodeButton.layer.borderColor = Theme.Color.androidAccent.cgColor
        sendCodeButton.layer.cornerRadius = Theme.Metric.cornerMedium
        sendCodeButton.widthAnchor.constraint(equalToConstant: 108).isActive = true
        sendCodeButton.addTarget(self, action: #selector(sendCodeTapped), for: .touchUpInside)

        let mobileRow = UIStackView(arrangedSubviews: [mobileField, sendCodeButton])
        mobileRow.axis = .horizontal
        mobileRow.spacing = 8

        let stack = UIStackView(arrangedSubviews: [mobileRow, codeField, newField, confirmField])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        let hint = UILabel()
        hint.text = "验证码会发送到当前账号绑定的手机号；修改后请使用新密码登录。"
        hint.font = Theme.Font.caption
        hint.textColor = UIColor(white: 1, alpha: 0.5)
        hint.numberOfLines = 0
        hint.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(hint)

        NSLayoutConstraint.activate([
            background.topAnchor.constraint(equalTo: view.topAnchor),
            background.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            background.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            background.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            card.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),

            hint.topAnchor.constraint(equalTo: stack.bottomAnchor, constant: 12),
            hint.leadingAnchor.constraint(equalTo: stack.leadingAnchor),
            hint.trailingAnchor.constraint(equalTo: stack.trailingAnchor),
            hint.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),

            mobileRow.heightAnchor.constraint(equalToConstant: 48),
            codeField.heightAnchor.constraint(equalToConstant: 48),
            newField.heightAnchor.constraint(equalToConstant: 48),
            confirmField.heightAnchor.constraint(equalToConstant: 48)
        ])

        submitButton.setTitle("确认修改", for: .normal)
        submitButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .bold)
        submitButton.setTitleColor(Theme.Color.androidBgTop, for: .normal)
        submitButton.backgroundColor = Theme.Color.androidAccent
        submitButton.layer.cornerRadius = 22
        submitButton.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)
        submitButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(submitButton)

        NSLayoutConstraint.activate([
            submitButton.topAnchor.constraint(equalTo: card.bottomAnchor, constant: 24),
            submitButton.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            submitButton.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            submitButton.heightAnchor.constraint(equalToConstant: 46)
        ])
    }

    private func configure(_ field: UITextField,
                           placeholder: String,
                           keyboard: UIKeyboardType = .default,
                           secure: Bool = false) {
        field.font = Theme.Font.body
        field.textColor = .white
        field.backgroundColor = UIColor(white: 1, alpha: 0.08)
        field.layer.cornerRadius = 8
        field.keyboardType = keyboard
        field.isSecureTextEntry = secure
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 1))
        field.leftViewMode = .always
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: UIColor(white: 1, alpha: 0.35)]
        )
    }

    // MARK: - 验证码

    @objc private func sendCodeTapped() {
        view.endEditing(true)
        guard !isSendingCode else { return }

        let mobile = (mobileField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard PasswordValidator.isPlausibleMobile(mobile) else {
            showToast("请输入正确的手机号")
            return
        }

        isSendingCode = true
        updateSendButton()
        Task {
            do {
                try await LoginService.sendSmsCode(mobile: mobile, event: .changePwd)
                await MainActor.run {
                    self.isSendingCode = false
                    self.startCountdown()
                    self.showToast("验证码已发送")
                }
            } catch {
                await MainActor.run {
                    self.isSendingCode = false
                    self.updateSendButton()
                    self.showError(error)
                }
            }
        }
    }

    private func startCountdown() {
        countdown = 60
        timer?.invalidate()
        updateSendButton()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.countdown -= 1
            if self.countdown <= 0 {
                self.timer?.invalidate()
                self.timer = nil
            }
            self.updateSendButton()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func updateSendButton() {
        if countdown > 0 {
            sendCodeButton.setTitle("\(countdown)s", for: .normal)
            sendCodeButton.isEnabled = false
            sendCodeButton.alpha = 0.6
        } else if isSendingCode {
            sendCodeButton.setTitle("发送中…", for: .normal)
            sendCodeButton.isEnabled = false
            sendCodeButton.alpha = 0.6
        } else {
            sendCodeButton.setTitle("获取验证码", for: .normal)
            sendCodeButton.isEnabled = true
            sendCodeButton.alpha = 1
        }
    }

    // MARK: - 提交

    @objc private func submitTapped() {
        view.endEditing(true)
        guard !isSubmitting else { return }

        let mobile = (mobileField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let code = (codeField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let newPassword = newField.text ?? ""
        let confirmPassword = confirmField.text ?? ""

        if let problem = PhonePasswordChangeForm.validate(
            mobile: mobile,
            code: code,
            newPassword: newPassword,
            confirmPassword: confirmPassword
        ) {
            showToast(problem.message)
            return
        }

        isSubmitting = true
        submitButton.isEnabled = false
        showLoading("提交中")
        Task {
            do {
                try await SettingsExtrasService.verifyPasswordChangeSms(mobile: mobile, captcha: code)
                try await SettingsExtrasService.changePasswordBySms(
                    newPassword: newPassword,
                    confirmPassword: confirmPassword
                )
                await MainActor.run {
                    self.isSubmitting = false
                    self.hideLoading()
                    self.showToast("密码已修改")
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
