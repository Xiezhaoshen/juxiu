import UIKit

/// 支付密码(设置 / 修改)。
///
/// 线上 12/20 后台只保留了 `user/userAccount/setPassword` 与 `verPassword`:
/// - 没设置过:直接 `setPassword`;
/// - 已设置过:先 `verPassword` 校验原密码,再 `setPassword` 写入新密码。
///
/// 安卓旧版走的 `changePayPassword` / `updatePayPasswordByOld` 线上不存在,
/// 所以不照抄安卓的接口,只复用它的页面语义(6 位数字、原密码验证)。
final class PayPasswordViewController: BaseViewController {

    private let oldField = UITextField()
    private let newField = UITextField()
    private let confirmField = UITextField()
    private let submitButton = UIButton(type: .system)
    private let hintLabel = UILabel()

    private var hasPassword = false
    private var didLoadStatus = false
    private var isSubmitting = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "支付密码"
        setupUI()
        applyStatus()
        loadStatus()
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

        configure(oldField, placeholder: "原支付密码（6 位数字）")
        configure(newField, placeholder: "新支付密码（6 位数字）")
        configure(confirmField, placeholder: "确认新支付密码")

        let stack = UIStackView(arrangedSubviews: [oldField, newField, confirmField])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        hintLabel.font = Theme.Font.caption
        hintLabel.textColor = UIColor(white: 1, alpha: 0.5)
        hintLabel.numberOfLines = 0
        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(hintLabel)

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

            hintLabel.topAnchor.constraint(equalTo: stack.bottomAnchor, constant: 12),
            hintLabel.leadingAnchor.constraint(equalTo: stack.leadingAnchor),
            hintLabel.trailingAnchor.constraint(equalTo: stack.trailingAnchor),
            hintLabel.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),

            oldField.heightAnchor.constraint(equalToConstant: 48),
            newField.heightAnchor.constraint(equalToConstant: 48),
            confirmField.heightAnchor.constraint(equalToConstant: 48)
        ])

        submitButton.setTitle("设置支付密码", for: .normal)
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

    private func configure(_ field: UITextField, placeholder: String) {
        field.font = Theme.Font.body
        field.textColor = .white
        field.backgroundColor = UIColor(white: 1, alpha: 0.08)
        field.layer.cornerRadius = 8
        field.keyboardType = .numberPad
        field.isSecureTextEntry = true
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 1))
        field.leftViewMode = .always
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: UIColor(white: 1, alpha: 0.35)]
        )
    }

    private func applyStatus() {
        oldField.isHidden = !hasPassword
        oldField.isUserInteractionEnabled = hasPassword
        submitButton.isEnabled = didLoadStatus && !isSubmitting
        if !didLoadStatus {
            submitButton.alpha = 0.5
            hintLabel.text = "正在读取支付密码状态…"
            return
        }
        submitButton.alpha = 1
        if hasPassword {
            title = "修改支付密码"
            submitButton.setTitle("确认修改", for: .normal)
            hintLabel.text = "输入原支付密码验证身份，再设置 6 位数字的新支付密码。"
        } else {
            title = "设置支付密码"
            submitButton.setTitle("确认设置", for: .normal)
            hintLabel.text = "支付密码为 6 位数字，用于提现等资金操作。"
        }
    }

    private func loadStatus() {
        showLoading("读取中")
        Task {
            do {
                let status = try await SettingsExtrasService.fetchPayPasswordStatus()
                await MainActor.run {
                    self.hasPassword = status.hasPassword
                    self.didLoadStatus = true
                    self.hideLoading()
                    self.applyStatus()
                }
            } catch {
                await MainActor.run {
                    self.didLoadStatus = false
                    self.hideLoading()
                    self.applyStatus()
                    self.hintLabel.text = "无法读取支付密码状态，请返回后重试。"
                    self.showError(error)
                }
            }
        }
    }

    @objc private func submitTapped() {
        view.endEditing(true)
        guard didLoadStatus else {
            showToast("正在读取支付密码状态")
            return
        }
        guard !isSubmitting else { return }

        let oldPassword = (oldField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let newPassword = newField.text ?? ""
        let confirmPassword = confirmField.text ?? ""

        if let problem = PayPasswordPolicy.validate(
            isChange: hasPassword,
            oldPassword: oldPassword,
            newPassword: newPassword,
            confirmPassword: confirmPassword
        ) {
            showToast(problem.message)
            return
        }

        let changing = hasPassword
        isSubmitting = true
        submitButton.isEnabled = false
        submitButton.alpha = 0.5
        showLoading(changing ? "校验原支付密码" : "设置中")

        Task {
            do {
                if changing {
                    try await SettingsExtrasService.verifyPayPassword(oldPassword)
                }
                try await SettingsExtrasService.setPayPassword(newPassword)
                await MainActor.run {
                    self.isSubmitting = false
                    self.hideLoading()
                    self.showToast(changing ? "支付密码已修改" : "支付密码已设置")
                    self.navigationController?.popViewController(animated: true)
                }
            } catch {
                await MainActor.run {
                    self.isSubmitting = false
                    self.submitButton.isEnabled = true
                    self.submitButton.alpha = 1
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }
}
