import UIKit

/// 发红包。对应安卓 `SendRedPacketPop` + `SendRedPacketModePop`:
/// 红包类型(拼手气 / 口令)、金额、个数、倒计时(1/3/5 分钟)、口令。
final class RedPacketSendViewController: BaseViewController {

    private let roomId: String
    var onSent: (() -> Void)?

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let modeControl = UISegmentedControl(items: RedPacketParticipation.allCases.map(\.title))
    private let amountField = UITextField()
    private let quantityField = UITextField()
    private let countdownControl = UISegmentedControl(items: RedPacketCountdown.allCases.map(\.title))
    private let passwordField = UITextField()
    private let passwordRow = UIStackView()
    private let sendButton = WithdrawUI.primaryButton(title: "塞钱进红包")

    private var form = RedPacketForm()
    private var isSubmitting = false

    init(roomId: String) {
        self.roomId = roomId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "发红包"
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "取消", style: .plain, target: self, action: #selector(cancelTapped)
        )
        setupUI()
        render()
    }

    private func setupUI() {
        scrollView.keyboardDismissMode = .onDrag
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
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16)
        ])

        modeControl.selectedSegmentIndex = 0
        modeControl.selectedSegmentTintColor = Theme.Color.brand
        modeControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        modeControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        modeControl.addTarget(self, action: #selector(modeChanged), for: .valueChanged)
        modeControl.heightAnchor.constraint(equalToConstant: 32).isActive = true
        contentStack.addArrangedSubview(WithdrawUI.sectionTitle("红包类型"))
        contentStack.addArrangedSubview(modeControl)

        contentStack.addArrangedSubview(WithdrawUI.sectionTitle("总金额（星币）"))
        configure(field: amountField, placeholder: "0.00", keyboard: .decimalPad)
        amountField.addTarget(self, action: #selector(amountChanged), for: .editingChanged)
        contentStack.addArrangedSubview(amountField)

        contentStack.addArrangedSubview(WithdrawUI.sectionTitle("红包个数"))
        configure(field: quantityField, placeholder: "填写红包个数", keyboard: .numberPad)
        quantityField.addTarget(self, action: #selector(quantityChanged), for: .editingChanged)
        contentStack.addArrangedSubview(quantityField)

        contentStack.addArrangedSubview(WithdrawUI.sectionTitle("领取倒计时"))
        countdownControl.selectedSegmentIndex = 2
        countdownControl.selectedSegmentTintColor = Theme.Color.surfaceElevated
        countdownControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textPrimary], for: .selected)
        countdownControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textTertiary], for: .normal)
        countdownControl.addTarget(self, action: #selector(countdownChanged), for: .valueChanged)
        countdownControl.heightAnchor.constraint(equalToConstant: 32).isActive = true
        contentStack.addArrangedSubview(countdownControl)

        passwordRow.axis = .vertical
        passwordRow.spacing = 8
        passwordRow.addArrangedSubview(WithdrawUI.sectionTitle("红包口令"))
        configure(field: passwordField, placeholder: "输入口令，领取时需输入相同口令", keyboard: .default)
        passwordField.addTarget(self, action: #selector(passwordChanged), for: .editingChanged)
        passwordRow.addArrangedSubview(passwordField)
        contentStack.addArrangedSubview(passwordRow)

        let hint = UILabel()
        hint.font = Theme.Font.caption
        hint.textColor = Theme.Color.textTertiary
        hint.numberOfLines = 0
        hint.text = "红包金额从星币余额中扣除，未领取部分按后端规则退回。"
        contentStack.addArrangedSubview(hint)

        sendButton.addTarget(self, action: #selector(sendTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(sendButton)
    }

    private func configure(field: UITextField, placeholder: String, keyboard: UIKeyboardType) {
        field.font = UIFont.monospacedDigitSystemFont(ofSize: 17, weight: .semibold)
        field.textColor = Theme.Color.textPrimary
        field.backgroundColor = Theme.Color.surface
        field.layer.cornerRadius = Theme.Metric.cornerMedium
        field.keyboardType = keyboard
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        field.leftViewMode = .always
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
        field.inputAccessoryView = WithdrawUI.numericKeyboardToolbar(
            target: self, action: #selector(dismissKeyboard)
        )
        field.heightAnchor.constraint(equalToConstant: 48).isActive = true
    }

    private func render() {
        passwordRow.isHidden = form.mode != .password
        sendButton.isEnabled = !isSubmitting
        sendButton.alpha = isSubmitting ? 0.4 : 1
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    @objc private func modeChanged() {
        form.mode = RedPacketParticipation(rawValue: modeControl.selectedSegmentIndex) ?? .lucky
        render()
    }

    @objc private func amountChanged() {
        form.amount = Double(amountField.text ?? "") ?? 0
    }

    @objc private func quantityChanged() {
        form.quantity = Int(quantityField.text ?? "") ?? 0
    }

    @objc private func countdownChanged() {
        let all = RedPacketCountdown.allCases
        if all.indices.contains(countdownControl.selectedSegmentIndex) {
            form.countDown = all[countdownControl.selectedSegmentIndex]
        }
    }

    @objc private func passwordChanged() {
        form.password = passwordField.text ?? ""
    }

    @objc private func sendTapped() {
        view.endEditing(true)
        guard !isSubmitting else { return }
        form.amount = Double(amountField.text ?? "") ?? 0
        form.quantity = Int(quantityField.text ?? "") ?? 0
        form.password = passwordField.text ?? ""

        if let error = RedPacketValidator.validate(form) {
            showToast(error.localizedDescription)
            return
        }
        if form.quantity > 100 {
            showToast("红包个数不能超过 100")
            return
        }

        let alert = UIAlertController(
            title: "确认发红包",
            message: "\(form.mode.title) · \(String(format: "%.2f", form.amount)) 星币 · \(form.quantity) 个 · \(form.countDown.title)",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "发送", style: .default) { [weak self] _ in
            self?.send()
        })
        present(alert, animated: true)
    }

    private func send() {
        isSubmitting = true
        render()
        showLoading("发送中")
        Task {
            do {
                try await RedPacketService.send(roomId: roomId, form: form)
                await MainActor.run {
                    self.isSubmitting = false
                    self.hideLoading()
                    self.showToast("红包已发出")
                    self.onSent?()
                    self.dismiss(animated: true)
                }
            } catch {
                await MainActor.run {
                    self.isSubmitting = false
                    self.hideLoading()
                    self.showError(error)
                    self.render()
                }
            }
        }
    }
}
