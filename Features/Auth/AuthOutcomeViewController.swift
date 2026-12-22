import UIKit

/// 实名认证结果页(安卓 `AuthFaceOutComeActivity`)。
///
/// 两种状态:审核通过 / 认证未通过。通过 → 「确定」关闭;
/// 未通过 → 「重新认证」回到表单,另有「取消」直接关掉。
final class AuthOutcomeViewController: BaseViewController {

    enum Outcome {
        case passed
        case failed
    }

    private let outcome: Outcome

    init(outcome: Outcome) {
        self.outcome = outcome
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "实名认证"
        setupUI()
    }

    private func setupUI() {
        let icon = UIImageView(image: UIImage(systemName: outcome == .passed
                                              ? "checkmark.circle.fill"
                                              : "xmark.circle.fill"))
        icon.tintColor = outcome == .passed ? Theme.Color.success : Theme.Color.live
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(icon)

        let statusLabel = UILabel()
        statusLabel.text = outcome == .passed ? "审核通过" : "认证未通过"
        statusLabel.font = UIFont.systemFont(ofSize: 20, weight: .bold)
        statusLabel.textColor = .white
        statusLabel.textAlignment = .center
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusLabel)

        let tipLabel = UILabel()
        tipLabel.text = outcome == .passed ? "你的实名认证已通过" : "请核对资料后重试"
        tipLabel.font = Theme.Font.footnote
        tipLabel.textColor = UIColor(white: 1, alpha: 0.7)
        tipLabel.textAlignment = .center
        tipLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tipLabel)

        let submitButton = UIButton(type: .system)
        submitButton.setTitle(outcome == .passed ? "确定" : "重新认证", for: .normal)
        submitButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .bold)
        submitButton.setTitleColor(Theme.Color.androidBgTop, for: .normal)
        submitButton.backgroundColor = Theme.Color.androidAccent
        submitButton.layer.cornerRadius = 22
        submitButton.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)
        submitButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(submitButton)

        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            icon.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 100),
            icon.widthAnchor.constraint(equalToConstant: 72),
            icon.heightAnchor.constraint(equalToConstant: 72),

            statusLabel.topAnchor.constraint(equalTo: icon.bottomAnchor, constant: 20),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),

            tipLabel.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 8),
            tipLabel.leadingAnchor.constraint(equalTo: statusLabel.leadingAnchor),
            tipLabel.trailingAnchor.constraint(equalTo: statusLabel.trailingAnchor),

            submitButton.topAnchor.constraint(equalTo: tipLabel.bottomAnchor, constant: 40),
            submitButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            submitButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            submitButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    @objc private func submitTapped() {
        if outcome == .passed {
            navigationController?.popViewController(animated: true)
        } else {
            let realAuth = RealAuthViewController()
            navigationController?.pushViewController(realAuth, animated: true)
        }
    }
}
