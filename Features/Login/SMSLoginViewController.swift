import UIKit

/// 验证码登录。
///
/// 流程:`sms/aliSend` 发码 → `user/loginForCaptcha` 校验并登录。
///
/// 一个容易被忽略的点:**发码接口要带 `event`**。
/// 后端 `CommonConstant.SMS_EVENT_LOGIN = "login"`,
/// 不同用途(注册/找回密码/换绑手机)的验证码不能互相通用,
/// 传错 `event` 会出现「码是对的但校验不过」。
final class SMSLoginViewController: BaseViewController {

    private let mobileField = UITextField()
    private let codeField = UITextField()
    private let sendCodeButton = UIButton(type: .system)
    private let loginButton = UIButton(type: .system)

    private var countdown = 0
    private var timer: Timer?

    deinit {
        timer?.invalidate()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "验证码登录"
        setupUI()
    }

    // MARK: - UI

    private func setupUI() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 32),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])

        configure(mobileField, placeholder: "手机号", keyboard: .phonePad)
        stack.addArrangedSubview(mobileField)

        // 验证码 + 发送按钮
        let codeRow = UIStackView()
        codeRow.axis = .horizontal
        codeRow.spacing = 10

        configure(codeField, placeholder: "验证码", keyboard: .numberPad)
        codeRow.addArrangedSubview(codeField)

        sendCodeButton.setTitle("获取验证码", for: .normal)
        sendCodeButton.titleLabel?.font = Theme.Font.footnote
        sendCodeButton.setTitleColor(Theme.Color.brand, for: .normal)
        sendCodeButton.layer.borderWidth = 1
        sendCodeButton.layer.borderColor = Theme.Color.brand.cgColor
        sendCodeButton.layer.cornerRadius = Theme.Metric.cornerMedium
        sendCodeButton.widthAnchor.constraint(equalToConstant: 108).isActive = true
        sendCodeButton.addTarget(self, action: #selector(sendCodeTapped), for: .touchUpInside)
        codeRow.addArrangedSubview(sendCodeButton)

        stack.addArrangedSubview(codeRow)

        loginButton.setTitle("登录", for: .normal)
        loginButton.titleLabel?.font = Theme.Font.title
        loginButton.setTitleColor(.white, for: .normal)
        loginButton.backgroundColor = Theme.Color.brand
        loginButton.layer.cornerRadius = 24
        loginButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        loginButton.addTarget(self, action: #selector(loginTapped), for: .touchUpInside)
        stack.addArrangedSubview(loginButton)

        let hint = UILabel()
        hint.font = Theme.Font.caption
        hint.textColor = Theme.Color.textTertiary
        hint.numberOfLines = 0
        hint.text = "未注册的手机号在验证通过后会自动创建账号。"
        stack.addArrangedSubview(hint)
    }

    private func configure(_ field: UITextField, placeholder: String, keyboard: UIKeyboardType) {
        field.keyboardType = keyboard
        field.font = Theme.Font.body
        field.textColor = Theme.Color.textPrimary
        field.backgroundColor = Theme.Color.surface
        field.layer.cornerRadius = Theme.Metric.cornerMedium
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        field.leftViewMode = .always
        field.heightAnchor.constraint(equalToConstant: 48).isActive = true
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
    }

    // MARK: - Actions

    @objc private func sendCodeTapped() {
        let mobile = mobileField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        guard mobile.count == 11 else {
            showToast("请输入正确的手机号")
            return
        }
        guard countdown == 0 else { return }

        sendCodeButton.isEnabled = false
        Task {
            do {
                try await LoginService.sendSmsCode(mobile: mobile, event: .login)
                await MainActor.run {
                    showToast("验证码已发送")
                    startCountdown()
                }
            } catch {
                await MainActor.run {
                    sendCodeButton.isEnabled = true
                    showError(error)
                }
            }
        }
    }

    private func startCountdown() {
        countdown = 60
        updateCountdownTitle()

        timer?.invalidate()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            self.countdown -= 1
            if self.countdown <= 0 {
                timer.invalidate()
                self.sendCodeButton.isEnabled = true
            }
            self.updateCountdownTitle()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func updateCountdownTitle() {
        if countdown > 0 {
            sendCodeButton.setTitle("\(countdown)s", for: .normal)
            sendCodeButton.alpha = 0.5
        } else {
            sendCodeButton.setTitle("获取验证码", for: .normal)
            sendCodeButton.alpha = 1
        }
    }

    @objc private func loginTapped() {
        view.endEditing(true)

        let mobile = mobileField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        let code = codeField.text?.trimmingCharacters(in: .whitespaces) ?? ""

        guard mobile.count == 11 else {
            showToast("请输入正确的手机号")
            return
        }
        guard !code.isEmpty else {
            showToast("请输入验证码")
            return
        }

        showLoading("登录中")
        Task {
            do {
                let result = try await LoginService.login(mobile: mobile, captcha: code, event: .login)
                await LoginService.completeSignIn(result)
                await MainActor.run {
                    hideLoading()
                    showToast("登录成功")
                    // 连跳两层:先关掉验证码页,再关掉登录页
                    navigationController?.dismiss(animated: true)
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
