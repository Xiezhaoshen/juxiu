import UIKit

/// 我的 · 钱包。
///
/// iOS 版与 Android 版的**关键差异**:
/// - 充值只有一个入口,就是 IAP 内购(苹果 3.1.1)
/// - 必须提供「恢复购买」按钮(苹果 3.1.1 明确要求)
/// - 提现在 iOS 上走的是同一套 H5/服务端流程,但**不能出现外部支付购买金币**的入口
final class WalletViewController: BaseViewController {

    private struct Balance {
        var coin: Double = 0
        var diamond: Double = 0
        var point: Double = 0
    }

    private var balance = Balance()
    private let coinLabel = UILabel()
    private let diamondLabel = UILabel()
    private let pointLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "我的钱包"
        setupUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        Task { await loadBalance() }
    }

    // MARK: - UI

    private func setupUI() {
        let card = UIView()
        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerLarge
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        stack.addArrangedSubview(makeBalanceColumn(title: "金币", valueLabel: coinLabel))
        stack.addArrangedSubview(makeBalanceColumn(title: "钻石", valueLabel: diamondLabel))
        stack.addArrangedSubview(makeBalanceColumn(title: "积分", valueLabel: pointLabel))

        let rechargeButton = makeActionButton(title: "充值金币", highlighted: true)
        rechargeButton.addTarget(self, action: #selector(rechargeTapped), for: .touchUpInside)

        let withdrawButton = makeActionButton(title: "提现", highlighted: true)
        withdrawButton.addTarget(self, action: #selector(withdrawTapped), for: .touchUpInside)

        let exchangeButton = makeActionButton(title: "星钻兑换", highlighted: false)
        exchangeButton.addTarget(self, action: #selector(exchangeTapped), for: .touchUpInside)

        let restoreButton = makeActionButton(title: "恢复购买", highlighted: false)
        restoreButton.addTarget(self, action: #selector(restoreTapped), for: .touchUpInside)

        let billButton = makeActionButton(title: "金币账单", highlighted: false)
        billButton.addTarget(self, action: #selector(billTapped), for: .touchUpInside)

        let diamondButton = makeActionButton(title: "钻石明细", highlighted: false)
        diamondButton.addTarget(self, action: #selector(diamondBillTapped), for: .touchUpInside)

        let notice = UILabel()
        notice.text = "iOS 端金币充值仅支持 App Store 内购。\n根据苹果规定,虚拟商品不可使用第三方支付。"
        notice.font = Theme.Font.caption
        notice.textColor = Theme.Color.textTertiary
        notice.numberOfLines = 0
        notice.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(notice)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Theme.Metric.horizontalInset),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Theme.Metric.horizontalInset),
            card.heightAnchor.constraint(equalToConstant: 96),

            stack.topAnchor.constraint(equalTo: card.topAnchor),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor),

            rechargeButton.topAnchor.constraint(equalTo: card.bottomAnchor, constant: 24),
            rechargeButton.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            rechargeButton.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            rechargeButton.heightAnchor.constraint(equalToConstant: 48),

            withdrawButton.topAnchor.constraint(equalTo: rechargeButton.bottomAnchor, constant: 12),
            withdrawButton.leadingAnchor.constraint(equalTo: rechargeButton.leadingAnchor),
            withdrawButton.trailingAnchor.constraint(equalTo: rechargeButton.trailingAnchor),
            withdrawButton.heightAnchor.constraint(equalToConstant: 48),

            exchangeButton.topAnchor.constraint(equalTo: withdrawButton.bottomAnchor, constant: 12),
            exchangeButton.leadingAnchor.constraint(equalTo: rechargeButton.leadingAnchor),
            exchangeButton.trailingAnchor.constraint(equalTo: rechargeButton.trailingAnchor),
            exchangeButton.heightAnchor.constraint(equalToConstant: 48),

            restoreButton.topAnchor.constraint(equalTo: exchangeButton.bottomAnchor, constant: 12),
            restoreButton.leadingAnchor.constraint(equalTo: rechargeButton.leadingAnchor),
            restoreButton.trailingAnchor.constraint(equalTo: rechargeButton.trailingAnchor),
            restoreButton.heightAnchor.constraint(equalToConstant: 48),

            billButton.topAnchor.constraint(equalTo: restoreButton.bottomAnchor, constant: 12),
            billButton.leadingAnchor.constraint(equalTo: rechargeButton.leadingAnchor),
            billButton.trailingAnchor.constraint(equalTo: rechargeButton.trailingAnchor),
            billButton.heightAnchor.constraint(equalToConstant: 48),

            diamondButton.topAnchor.constraint(equalTo: billButton.bottomAnchor, constant: 12),
            diamondButton.leadingAnchor.constraint(equalTo: rechargeButton.leadingAnchor),
            diamondButton.trailingAnchor.constraint(equalTo: rechargeButton.trailingAnchor),
            diamondButton.heightAnchor.constraint(equalToConstant: 48),

            notice.topAnchor.constraint(equalTo: diamondButton.bottomAnchor, constant: 24),
            notice.leadingAnchor.constraint(equalTo: rechargeButton.leadingAnchor),
            notice.trailingAnchor.constraint(equalTo: rechargeButton.trailingAnchor)
        ])
    }

    private func makeBalanceColumn(title: String, valueLabel: UILabel) -> UIView {
        let container = UIView()
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = Theme.Font.caption
        titleLabel.textColor = Theme.Color.textSecondary
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        valueLabel.text = "—"
        valueLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 19, weight: .semibold)
        valueLabel.textColor = Theme.Color.gold
        valueLabel.textAlignment = .center
        valueLabel.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(titleLabel)
        container.addSubview(valueLabel)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: container.topAnchor, constant: 24),
            titleLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            valueLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            valueLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor)
        ])

        return container
    }

    private func makeActionButton(title: String, highlighted: Bool) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.bodyMedium
        button.setTitleColor(highlighted ? .white : Theme.Color.textPrimary, for: .normal)
        button.backgroundColor = highlighted ? Theme.Color.brand : Theme.Color.surface
        button.layer.cornerRadius = 24
        button.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(button)
        return button
    }

    // MARK: - 数据

    private func loadBalance() async {
        guard AuthManager.shared.isLoggedIn else { return }

        do {
            let raw = try await APIClient.shared.request(
                Endpoint(path: API.Account.myMoney, method: .get),
                as: JSONObject.self
            )
            // 后端 `getUserMoney` 的字段名待「自检」页实测确认,这里多候选兜底
            let nested = raw.object("userExtend", "user") ?? raw
            balance = Balance(
                coin: nested.double("integralNum", "integral_num", "gold") ?? 0,
                diamond: nested.double("diamondNum", "diamond_num") ?? 0,
                point: nested.double("pointNum", "point_num") ?? 0
            )
            await MainActor.run { render() }
        } catch {
            await MainActor.run { showError(error) }
        }
    }

    private func render() {
        coinLabel.text = Self.format(balance.coin)
        diamondLabel.text = Self.format(balance.diamond)
        pointLabel.text = Self.format(balance.point)
    }

    private static func format(_ value: Double) -> String {
        if value >= 10000 {
            return String(format: "%.1f万", value / 10000)
        }
        return String(format: "%.0f", value)
    }

    // MARK: - Actions

    @objc private func rechargeTapped() {
        navigationController?.pushViewController(RechargeViewController(), animated: true)
    }

    @objc private func withdrawTapped() {
        navigationController?.pushViewController(WithdrawViewController(), animated: true)
    }

    @objc private func exchangeTapped() {
        navigationController?.pushViewController(ExchangeViewController(), animated: true)
    }

    @objc private func diamondBillTapped() {
        navigationController?.pushViewController(DiamondBillViewController(), animated: true)
    }

    @objc private func restoreTapped() {
        guard #available(iOS 15.0, *) else {
            showToast("当前系统版本不支持内购恢复")
            return
        }

        showLoading("恢复中")
        Task {
            let count = await PaymentService.shared.restoreAndReplay()
            await MainActor.run {
                hideLoading()
                showToast(count > 0 ? "已恢复 \(count) 笔购买" : "没有可恢复的购买")
                Task { await loadBalance() }
            }
        }
    }

    @objc private func billTapped() {
        navigationController?.pushViewController(BillListViewController(), animated: true)
    }
}
