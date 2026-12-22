import UIKit

/// 更换手机号。对应安卓 `ModifyPhoneActivity` / `BindPhoneActivity`:
/// 发送 `changePhone` 短信验证码后调用 `user/changeMobile`。
final class ChangePhoneViewController: BaseViewController {

    private let mobileField = UITextField()
    private let codeField = UITextField()
    private let sendCodeButton = UIButton(type: .system)
    private let submitButton = UIButton(type: .system)

    private var countdown = 0
    private var timer: Timer?
    private var isSubmitting = false
    private var isSendingCode = false

    deinit {
        timer?.invalidate()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "更换手机号"
        setupUI()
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

        configure(mobileField, placeholder: "新手机号", keyboard: .phonePad)
        configure(codeField, placeholder: "短信验证码", keyboard: .numberPad)
        codeField.addTarget(self, action: #selector(codeChanged), for: .editingChanged)

        sendCodeButton.setTitle("获取验证码", for: .normal)
        sendCodeButton.titleLabel?.font = Theme.Font.footnote
        sendCodeButton.setTitleColor(Theme.Color.androidAccent, for: .normal)
        sendCodeButton.layer.borderWidth = 1
        sendCodeButton.layer.borderColor = Theme.Color.androidAccent.cgColor
        sendCodeButton.layer.cornerRadius = Theme.Metric.cornerMedium
        sendCodeButton.addTarget(self, action: #selector(sendCodeTapped), for: .touchUpInside)

        let mobileRow = UIStackView(arrangedSubviews: [mobileField, sendCodeButton])
        mobileRow.axis = .horizontal
        mobileRow.spacing = 8
        mobileRow.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(mobileRow)

        codeField.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(codeField)

        let hint = UILabel()
        hint.text = "更换后请使用新手机号登录。"
        hint.font = Theme.Font.caption
        hint.textColor = UIColor(white: 1, alpha: 0.5)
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

            mobileRow.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            mobileRow.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            mobileRow.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            mobileRow.heightAnchor.constraint(equalToConstant: 48),

            sendCodeButton.widthAnchor.constraint(equalToConstant: 108),

            codeField.topAnchor.constraint(equalTo: mobileRow.bottomAnchor, constant: 12),
            codeField.leadingAnchor.constraint(equalTo: mobileRow.leadingAnchor),
            codeField.trailingAnchor.constraint(equalTo: mobileRow.trailingAnchor),
            codeField.heightAnchor.constraint(equalToConstant: 48),

            hint.topAnchor.constraint(equalTo: codeField.bottomAnchor, constant: 12),
            hint.leadingAnchor.constraint(equalTo: mobileRow.leadingAnchor),
            hint.trailingAnchor.constraint(equalTo: mobileRow.trailingAnchor),
            hint.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16)
        ])

        submitButton.setTitle("确认更换", for: .normal)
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

    private func configure(_ field: UITextField, placeholder: String, keyboard: UIKeyboardType) {
        field.font = Theme.Font.body
        field.textColor = .white
        field.backgroundColor = UIColor(white: 1, alpha: 0.08)
        field.layer.cornerRadius = 8
        field.keyboardType = keyboard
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
        let mobile = mobileField.text ?? ""
        if let error = PhoneChangeService.validate(mobile) {
            showToast(error)
            return
        }
        isSendingCode = true
        updateSendButton()
        Task {
            do {
                try await LoginService.sendSmsCode(mobile: mobile, event: .changePhone)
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

    @objc private func codeChanged() {
        updateSendButton()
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
        let mobile = mobileField.text ?? ""
        if let error = PhoneChangeService.validate(mobile) {
            showToast(error)
            return
        }
        let code = (codeField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else {
            showToast("请输入验证码")
            return
        }

        isSubmitting = true
        submitButton.isEnabled = false
        showLoading("提交中")
        Task {
            do {
                try await PhoneChangeService.change(mobile: mobile, captcha: code)
                await MainActor.run {
                    self.isSubmitting = false
                    self.hideLoading()
                    self.showToast("手机号已更换")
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
