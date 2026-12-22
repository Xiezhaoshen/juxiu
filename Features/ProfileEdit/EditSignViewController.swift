import UIKit

/// 修改个性签名。
///
/// 对应 Android:
/// - `user-lib/EditSignActivity`(右侧「保存」、内容为空拦截)
/// - `user-lib/PersonalProfileActivity`(签名输入后回传)
///
/// 后端 `saveUserInfo` 接受 `signature` 字段;两个 Android 页面原本分别注释/间接提交,
/// 这里补成直接保存。
final class EditSignViewController: BaseViewController {

    private let textView = UITextView()
    private let placeholderLabel = UILabel()
    private let counterLabel = UILabel()
    private let initialSign: String
    private let onSaved: ((String) -> Void)?

    init(currentSign: String, onSaved: ((String) -> Void)? = nil) {
        self.initialSign = currentSign
        self.onSaved = onSaved
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "个性签名"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "保存",
            style: .plain,
            target: self,
            action: #selector(saveTapped)
        )
        setupUI()
    }

    private func setupUI() {
        textView.text = initialSign
        textView.font = Theme.Font.body
        textView.textColor = Theme.Color.textPrimary
        textView.backgroundColor = Theme.Color.surface
        textView.layer.cornerRadius = Theme.Metric.cornerMedium
        textView.textContainerInset = UIEdgeInsets(top: 12, left: 10, bottom: 12, right: 10)
        textView.delegate = self
        textView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(textView)

        placeholderLabel.text = "介绍一下自己吧"
        placeholderLabel.font = Theme.Font.body
        placeholderLabel.textColor = Theme.Color.textTertiary
        placeholderLabel.isUserInteractionEnabled = false
        placeholderLabel.isHidden = !initialSign.isEmpty
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
        textView.addSubview(placeholderLabel)

        counterLabel.font = Theme.Font.caption
        counterLabel.textColor = Theme.Color.textTertiary
        counterLabel.textAlignment = .right
        counterLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(counterLabel)

        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            textView.heightAnchor.constraint(equalToConstant: 150),

            placeholderLabel.topAnchor.constraint(equalTo: textView.topAnchor, constant: 12),
            placeholderLabel.leadingAnchor.constraint(equalTo: textView.leadingAnchor, constant: 15),
            placeholderLabel.trailingAnchor.constraint(lessThanOrEqualTo: textView.trailingAnchor, constant: -15),

            counterLabel.topAnchor.constraint(equalTo: textView.bottomAnchor, constant: 8),
            counterLabel.trailingAnchor.constraint(equalTo: textView.trailingAnchor)
        ])

        updateCounter()
    }

    private func updateCounter() {
        let count = (textView.text ?? "").count
        counterLabel.text = "\(count)/\(ProfileEditValidator.signatureMax)"
        placeholderLabel.isHidden = !(textView.text ?? "").isEmpty
    }

    @objc private func saveTapped() {
        view.endEditing(true)
        let sign = (textView.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        if let error = ProfileEditValidator.signatureError(sign) {
            showToast(error.message)
            return
        }

        showLoading("保存中")
        Task {
            do {
                try await ProfileEditService.updateSignature(sign)
                await MainActor.run {
                    self.hideLoading()
                    self.onSaved?(sign)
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

extension EditSignViewController: UITextViewDelegate {

    func textView(_ textView: UITextView,
                  shouldChangeTextIn range: NSRange,
                  replacementText text: String) -> Bool {
        let current = textView.text ?? ""
        guard let swiftRange = Range(range, in: current) else { return true }
        let next = current.replacingCharacters(in: swiftRange, with: text)
        return next.count <= ProfileEditValidator.signatureMax
    }

    func textViewDidChange(_ textView: UITextView) {
        updateCounter()
    }
}

/// Android `PersonalProfileActivity` 只是「输入签名 → 回传」的载体,
/// 真正生效的保存逻辑与 `EditSignViewController` 完全一致,这里沿用同一实现。
typealias PersonalProfileViewController = EditSignViewController
