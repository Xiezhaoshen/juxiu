import UIKit

/// 认证中心(安卓 `AuthCoreActivity`)。
///
/// 安卓这里列 6 个入口:实名认证 / 微信认证 / 支付宝认证 / 手机号绑定 /
/// 绑定银行卡 / 主播签约,除实名与手机号外**都要求先完成实名认证**。
/// iOS 先只做实名认证这一条闭环,其余按安卓的同一套门槛挡着并提示「待接入」——
/// 不假装它们能用。
final class CertificationViewController: BaseViewController {

    private let stack = UIStackView()
    private var snapshot: ProfileSnapshot?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "认证中心"
        setupUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        Task { await load() }
    }

    private func setupUI() {
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)

        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24)
        ])
    }

    private func load() async {
        guard AuthManager.shared.isLoggedIn else {
            await MainActor.run { render(nil) }
            return
        }
        do {
            let raw = try await APIClient.shared.request(
                Endpoint(path: API.Account.userCenter, method: .get),
                as: JSONObject.self
            )
            let snapshot = ProfileSnapshot(raw)
            await MainActor.run {
                self.snapshot = snapshot
                render(snapshot)
            }
        } catch {
            await MainActor.run { showError(error) }
        }
    }

    private func render(_ snapshot: ProfileSnapshot?) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let certified = snapshot?.isCertification ?? false

        let card = UIView()
        card.backgroundColor = UIColor(hex: 0x0C2A1D)
        card.layer.cornerRadius = 12
        let rows = UIStackView()
        rows.axis = .vertical
        rows.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(rows)
        NSLayoutConstraint.activate([
            rows.topAnchor.constraint(equalTo: card.topAnchor),
            rows.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            rows.bottomAnchor.constraint(equalTo: card.bottomAnchor)
        ])

        rows.addArrangedSubview(makeRow(
            title: "实名认证",
            detail: certified ? "已实名" : "未认证",
            highlighted: certified,
            action: #selector(realNameTapped)
        ))

        rows.addArrangedSubview(makeRow(
            title: "资质证明",
            detail: "查看",
            highlighted: false,
            action: #selector(openQualification)
        ))

        // 手机号绑定:只展示状态,换绑流程未接
        let mobile = snapshot?.mobile ?? ""
        rows.addArrangedSubview(makeRow(
            title: "手机号绑定",
            detail: mobile.isEmpty ? "未绑定" : mask(mobile),
            highlighted: !mobile.isEmpty,
            action: #selector(phoneTapped)
        ))

        // 绑定银行卡其实已经在提现模块里实现,这里直接跳过去。
        rows.addArrangedSubview(makeRow(
            title: "绑定银行卡",
            detail: certified ? "去绑定" : "需先实名",
            highlighted: false,
            action: #selector(bankCardTapped)
        ))

        // 安卓其余入口都要求先实名。支付宝认证复用提现模块已有的绑定页;
        // 微信认证还缺 iOS 微信 SDK / Universal Link,主播签约缺线上 sby 后端与慧眼 iOS SDK。
        rows.addArrangedSubview(makeRow(
            title: "微信认证",
            detail: certified ? "待接入" : "需先实名",
            highlighted: false,
            action: #selector(othersTapped)
        ))
        rows.addArrangedSubview(makeRow(
            title: "支付宝认证",
            detail: certified ? "去绑定" : "需先实名",
            highlighted: false,
            action: #selector(alipayTapped)
        ))
        rows.addArrangedSubview(makeRow(
            title: "主播签约",
            detail: certified ? "待接入" : "需先实名",
            highlighted: false,
            action: #selector(othersTapped)
        ))

        stack.addArrangedSubview(card)
    }

    private func makeRow(title: String,
                         detail: String,
                         highlighted: Bool,
                         action: Selector) -> UIView {
        let button = UIButton(type: .custom)
        button.heightAnchor.constraint(equalToConstant: 52).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)

        let label = UILabel()
        label.text = title
        label.font = Theme.Font.body
        label.textColor = .white
        label.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(label)

        let hint = UILabel()
        hint.text = detail
        hint.font = Theme.Font.footnote
        hint.textColor = highlighted ? Theme.Color.androidAccent : UIColor(white: 1, alpha: 0.5)
        hint.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(hint)

        let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
        chevron.tintColor = UIColor(white: 1, alpha: 0.35)
        chevron.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(chevron)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 16),
            label.centerYAnchor.constraint(equalTo: button.centerYAnchor),

            hint.trailingAnchor.constraint(equalTo: chevron.leadingAnchor, constant: -8),
            hint.centerYAnchor.constraint(equalTo: button.centerYAnchor),

            chevron.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -16),
            chevron.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 12),
            chevron.heightAnchor.constraint(equalToConstant: 16)
        ])
        return button
    }

    private func mask(_ mobile: String) -> String {
        guard mobile.count >= 7 else { return mobile }
        return mobile.prefix(3) + "****" + mobile.suffix(4)
    }

    // MARK: - 动作

    @objc private func openQualification() {
        navigationController?.pushViewController(QualificationListViewController(), animated: true)
    }

    @objc private func realNameTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        if snapshot?.isCertification == true {
            navigationController?.pushViewController(AuthOutcomeViewController(outcome: .passed), animated: true)
        } else {
            navigationController?.pushViewController(RealAuthViewController(), animated: true)
        }
    }

    @objc private func phoneTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        navigationController?.pushViewController(ChangePhoneViewController(), animated: true)
    }

    @objc private func othersTapped() {
        guard snapshot?.isCertification == true else {
            showToast("请先完成实名认证")
            return
        }
        showToast("该功能暂未接入")
    }

    @objc private func alipayTapped() {
        guard snapshot?.isCertification == true else {
            showToast("请先完成实名认证")
            return
        }
        navigationController?.pushViewController(AlipayBindViewController(account: nil), animated: true)
    }

    @objc private func bankCardTapped() {
        guard snapshot?.isCertification == true else {
            showToast("请先完成实名认证")
            return
        }
        navigationController?.pushViewController(BankCardListViewController(), animated: true)
    }
}
