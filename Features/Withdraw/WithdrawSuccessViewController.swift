import UIKit

/// 提现申请提交成功页。对应安卓 `SubmitReviewActivity` / `WithdrawSuccessActivity`。
final class WithdrawSuccessViewController: BaseViewController {

    private let method: WithdrawMethod
    private let diamonds: Double
    private let money: Double?

    init(method: WithdrawMethod, diamonds: Double, money: Double?) {
        self.method = method
        self.diamonds = diamonds
        self.money = money
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "提现申请"
        setupUI()
    }

    private func setupUI() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        let iconWrap = UIView()
        iconWrap.translatesAutoresizingMaskIntoConstraints = false
        iconWrap.heightAnchor.constraint(equalToConstant: 72).isActive = true

        let icon = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
        icon.tintColor = Theme.Color.success
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        iconWrap.addSubview(icon)
        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo: iconWrap.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: iconWrap.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 72),
            icon.heightAnchor.constraint(equalToConstant: 72)
        ])
        stack.addArrangedSubview(iconWrap)

        let title = UILabel()
        title.text = "提现申请已提交"
        title.font = Theme.Font.headline
        title.textColor = Theme.Color.textPrimary
        stack.addArrangedSubview(title)

        let detail = UILabel()
        detail.font = Theme.Font.body
        detail.textColor = Theme.Color.textSecondary
        detail.textAlignment = .center
        detail.numberOfLines = 0
        let moneyText = money.map { "，预计到账 ¥\(WithdrawFormatter.money($0))" } ?? ""
        detail.text = "\(method.title)提现 \(WithdrawFormatter.diamonds(diamonds)) 星钻\(moneyText)\n请等待人工审核。"
        stack.addArrangedSubview(detail)

        let recordsButton = WithdrawUI.primaryButton(title: "查看提现记录")
        recordsButton.addTarget(self, action: #selector(recordsTapped), for: .touchUpInside)
        stack.addArrangedSubview(recordsButton)

        let doneButton = WithdrawUI.secondaryButton(title: "完成")
        doneButton.addTarget(self, action: #selector(doneTapped), for: .touchUpInside)
        stack.addArrangedSubview(doneButton)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 80),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28)
        ])

        stack.setCustomSpacing(28, after: detail)
        stack.setCustomSpacing(12, after: recordsButton)
    }

    @objc private func recordsTapped() {
        navigationController?.pushViewController(WithdrawRecordsViewController(), animated: true)
    }

    @objc private func doneTapped() {
        guard let navigationController else {
            dismiss(animated: true)
            return
        }
        if let wallet = navigationController.viewControllers.first(where: { $0 is WalletViewController }) {
            navigationController.popToViewController(wallet, animated: true)
        } else {
            navigationController.popToRootViewController(animated: true)
        }
    }
}
