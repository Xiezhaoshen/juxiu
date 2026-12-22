import UIKit

/// 绑定 / 修改支付宝收款账号。
///
/// 对齐安卓 `BindingAliPayActivity` 与后端 `user/userAccount/bindUserAccount`:
/// 需要手机号 + 短信验证码 + 支付宝实名 + 支付宝账号。
final class AlipayBindViewController: BaseViewController {

    private let account: WithdrawAccount?
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let mobileField = WithdrawUI.textField(placeholder: "手机号", keyboard: .phonePad)
    private let nameField = WithdrawUI.textField(placeholder: "支付宝实名姓名")
    private let accountField = WithdrawUI.textField(placeholder: "支付宝账号")
    private let codeField = WithdrawUI.textField(placeholder: "短信验证码", keyboard: .numberPad)
    private let sendCodeButton = UIButton(type: .system)
    private let submitButton = WithdrawUI.primaryButton(title: "确认绑定")

    private var countdown = 0
    private var timer: Timer?

    init(account: WithdrawAccount?) {
        self.account = account
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        timer?.invalidate()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = account?.zfbIsBind == true ? "修改支付宝" : "绑定支付宝"
        setupUI()
        fill()
        loadMobileIfNeeded()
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
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 20),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20)
        ])

        mobileField.autocapitalizationType = .none
        nameField.autocapitalizationType = .none
        accountField.autocapitalizationType = .none

        sendCodeButton.setTitle("获取验证码", for: .normal)
        sendCodeButton.titleLabel?.font = Theme.Font.footnote
        sendCodeButton.setTitleColor(Theme.Color.brand, for: .normal)
        sendCodeButton.layer.borderWidth = 1
        sendCodeButton.layer.borderColor = Theme.Color.brand.cgColor
        sendCodeButton.layer.cornerRadius = Theme.Metric.cornerMedium
        sendCodeButton.widthAnchor.constraint(equalToConstant: 108).isActive = true
        sendCodeButton.addTarget(self, action: #selector(sendCodeTapped), for: .touchUpInside)

        let codeRow = UIStackView(arrangedSubviews: [codeField, sendCodeButton])
        codeRow.axis = .horizontal
        codeRow.spacing = 10
        codeRow.alignment = .center

        contentStack.addArrangedSubview(mobileField)
        contentStack.addArrangedSubview(nameField)
        contentStack.addArrangedSubview(accountField)
        contentStack.addArrangedSubview(codeRow)

        let hint = UILabel()
        hint.font = Theme.Font.caption
        hint.textColor = Theme.Color.textTertiary
        hint.numberOfLines = 0
        hint.text = "验证码会发送到上方手机号（短信用途：绑定/验证手机号），用于确认是本人操作。"
        contentStack.addArrangedSubview(hint)

        submitButton.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(submitButton)
    }

    private func fill() {
        if let account {
            nameField.text = account.zfbName
            accountField.text = account.aliAccountNo
        }
        if let mobile = AuthManager.shared.currentUser?.mobile, !mobile.isEmpty {
            mobileField.text = mobile
        }
    }

    private func loadMobileIfNeeded() {
        guard (mobileField.text ?? "").isEmpty else { return }
        Task {
            let mobile = await WithdrawService.loadMobile()
            guard let mobile, !mobile.isEmpty else { return }
            await MainActor.run {
                if (self.mobileField.text ?? "").isEmpty {
                    self.mobileField.text = mobile
                }
            }
        }
    }

    @objc private func sendCodeTapped() {
        view.endEditing(true)
        let mobile = (mobileField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard mobile.count == 11 else {
            showToast("请输入正确的手机号")
            return
        }
        guard countdown == 0 else { return }

        sendCodeButton.isEnabled = false
        Task {
            do {
                try await LoginService.sendSmsCode(mobile: mobile, event: .verifyPhone)
                await MainActor.run {
                    self.showToast("验证码已发送")
                    self.startCountdown()
                }
            } catch {
                await MainActor.run {
                    self.sendCodeButton.isEnabled = true
                    self.showError(error)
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

    @objc private func submitTapped() {
        view.endEditing(true)
        let mobile = (mobileField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let name = (nameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let aliAccount = (accountField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let code = (codeField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        guard mobile.count == 11 else {
            showToast("请输入正确的手机号")
            return
        }
        guard !name.isEmpty else {
            showToast("请输入支付宝实名姓名")
            return
        }
        guard !aliAccount.isEmpty else {
            showToast("请输入支付宝账号")
            return
        }
        guard !code.isEmpty else {
            showToast("请输入短信验证码")
            return
        }

        showLoading("绑定中")
        Task {
            do {
                try await WithdrawService.bindAlipay(mobile: mobile,
                                                     accountName: name,
                                                     aliAccountNo: aliAccount,
                                                     captcha: code)
                await MainActor.run {
                    self.hideLoading()
                    self.showToast("绑定成功")
                    self.navigationController?.popViewController(animated: true)
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }
}
