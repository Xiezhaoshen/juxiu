import UIKit

/// 修改昵称。
///
/// 对应 Android:
/// - `base-lib` 的昵称输入页 `PersonalNameActivity`
/// - `user-lib` 的 `EditNameActivity`
///
/// 两个 Android 页面本身都没有真正发起保存请求(只把结果回传/空实现),
/// 但后端 `user/userExtend/saveUserInfo` 明确接受 `nickname` 字段,
/// 所以这里补成完整链路:校验 → 保存 → 回调/返回。
final class EditNameViewController: BaseViewController {

    private let nameField = UITextField()
    private let initialName: String
    private let onSaved: ((String) -> Void)?

    init(currentName: String, onSaved: ((String) -> Void)? = nil) {
        self.initialName = currentName
        self.onSaved = onSaved
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "修改昵称"
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(title: "保存", style: .plain, target: self, action: #selector(saveTapped)),
            UIBarButtonItem(title: "随机", style: .plain, target: self, action: #selector(randomTapped))
        ]
        setupUI()
    }

    private func setupUI() {
        nameField.text = initialName
        nameField.placeholder = "请输入昵称"
        nameField.font = Theme.Font.body
        nameField.textColor = Theme.Color.textPrimary
        nameField.backgroundColor = Theme.Color.surface
        nameField.layer.cornerRadius = Theme.Metric.cornerMedium
        nameField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        nameField.leftViewMode = .always
        nameField.delegate = self
        nameField.autocorrectionType = .no
        nameField.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(nameField)

        let hintLabel = UILabel()
        hintLabel.text = "昵称长度为2-10个字符"
        hintLabel.font = Theme.Font.caption
        hintLabel.textColor = Theme.Color.textTertiary
        hintLabel.numberOfLines = 0
        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hintLabel)

        NSLayoutConstraint.activate([
            nameField.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            nameField.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            nameField.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            nameField.heightAnchor.constraint(equalToConstant: 48),

            hintLabel.topAnchor.constraint(equalTo: nameField.bottomAnchor, constant: 10),
            hintLabel.leadingAnchor.constraint(equalTo: nameField.leadingAnchor),
            hintLabel.trailingAnchor.constraint(equalTo: nameField.trailingAnchor)
        ])
    }

    @objc private func randomTapped() {
        showLoading("生成昵称")
        Task {
            do {
                let name = try await RandomNicknameService.fetch()
                await MainActor.run {
                    self.hideLoading()
                    guard !name.isEmpty else {
                        self.showToast("后台未返回随机昵称")
                        return
                    }
                    self.nameField.text = name
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    @objc private func saveTapped() {
        view.endEditing(true)
        let name = (nameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        if let error = ProfileEditValidator.nicknameError(name) {
            showToast(error.message)
            return
        }

        showLoading("保存中")
        Task {
            do {
                try await ProfileEditService.updateNickname(name)
                await MainActor.run {
                    self.hideLoading()
                    self.nameField.text = name
                    self.onSaved?(name)
                    self.showToast("修改成功")
                    self.goBack()
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func goBack() {
        if let navigationController, navigationController.viewControllers.count > 1 {
            navigationController.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }
}

extension EditNameViewController: UITextFieldDelegate {

    func textField(_ textField: UITextField,
                   shouldChangeCharactersIn range: NSRange,
                   replacementString string: String) -> Bool {
        let current = textField.text ?? ""
        guard let swiftRange = Range(range, in: current) else { return true }
        let next = current.replacingCharacters(in: swiftRange, with: string)
        return next.count <= ProfileEditValidator.nicknameMax
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}
