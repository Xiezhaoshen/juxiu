import UIKit

/// 靓号登录(安卓 `LoginIdActivity`)。
///
/// 对应接口 `user/loginByShowId`:`showId`(用户资料里的靓号) + 密码。
final class LoginIdViewController: BaseViewController {

    private let showIdField = UITextField()
    private let passwordField = UITextField()
    private let loginButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "靓号登录"
        setupUI()
    }

    private func setupUI() {
        let scrollView = UIScrollView()
        scrollView.keyboardDismissMode = .onDrag
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        let hint = UILabel()
        hint.text = "使用靓号和密码登录"
        hint.font = Theme.Font.footnote
        hint.textColor = Theme.Color.textTertiary
        hint.textAlignment = .center
        stack.addArrangedSubview(hint)

        configure(showIdField, placeholder: "请输入靓号", keyboard: .numberPad)
        configure(passwordField, placeholder: "请输入密码", keyboard: .default)
        passwordField.isSecureTextEntry = true
        stack.addArrangedSubview(showIdField)
        stack.addArrangedSubview(passwordField)

        loginButton.setTitle("登录", for: .normal)
        loginButton.titleLabel?.font = Theme.Font.title
        loginButton.setTitleColor(.white, for: .normal)
        loginButton.backgroundColor = Theme.Color.brand
        loginButton.layer.cornerRadius = 24
        loginButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        loginButton.addTarget(self, action: #selector(loginTapped), for: .touchUpInside)
        stack.addArrangedSubview(loginButton)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 36),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -36),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -24)
        ])
    }

    private func configure(_ field: UITextField, placeholder: String, keyboard: UIKeyboardType) {
        field.keyboardType = keyboard
        field.font = Theme.Font.body
        field.textColor = Theme.Color.textPrimary
        field.backgroundColor = Theme.Color.surface
        field.layer.cornerRadius = Theme.Metric.cornerMedium
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        field.leftViewMode = .always
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.heightAnchor.constraint(equalToConstant: 48).isActive = true
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
    }

    @objc private func loginTapped() {
        view.endEditing(true)
        let showId = (showIdField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let password = passwordField.text ?? ""
        guard !showId.isEmpty, !password.isEmpty else {
            showToast("请输入靓号和密码")
            return
        }

        showLoading("登录中")
        Task {
            do {
                let result = try await LoginService.loginByShowId(showId: showId, password: password)
                await LoginService.completeSignIn(result)
                await MainActor.run {
                    self.hideLoading()
                    self.showToast("登录成功")
                    self.view.window?.rootViewController?.dismiss(animated: true)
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
