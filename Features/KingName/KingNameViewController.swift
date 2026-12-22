import UIKit

/// 修改称号 / 靓号。
///
/// 对应 Android `ModifyKingNameActivity`:
/// 输入最多 4 个字符,提交 `user/userExtend/setKingName`(`kingName`)。
/// Android 在次数为 0 时弹「续费爵位」引导;iOS 端爵位支付尚未接入,
/// 这里明确展示原因并禁用提交,避免给一个点了没反应的按钮。
final class KingNameViewController: BaseViewController {

    /// 保存成功后回调新称号(可选)。父页面可用它刷新「我的」等处的缓存。
    var onSaved: ((String) -> Void)?

    private let fieldTitleLabel = UILabel()
    private let inputContainer = UIView()
    private let kingNameField = UITextField()
    private let titleBadgeLabel = UILabel()
    private let currentLabel = UILabel()
    private let tipsLabel = UILabel()
    private let saveButton = UIButton(type: .system)

    private var status: KingNameStatus?

    init(onSaved: ((String) -> Void)? = nil) {
        self.onSaved = onSaved
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "设置称号"
        setupUI()
        loadStatus()
    }

    private func setupUI() {
        fieldTitleLabel.text = "称号"
        fieldTitleLabel.font = Theme.Font.body
        fieldTitleLabel.textColor = Theme.Color.textPrimary
        fieldTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(fieldTitleLabel)

        inputContainer.backgroundColor = Theme.Color.surface
        inputContainer.layer.cornerRadius = Theme.Metric.cornerSmall
        inputContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(inputContainer)

        kingNameField.placeholder = "请设置称号"
        kingNameField.font = Theme.Font.body
        kingNameField.textColor = Theme.Color.textPrimary
        kingNameField.attributedPlaceholder = NSAttributedString(
            string: "请设置称号",
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
        kingNameField.returnKeyType = .done
        kingNameField.delegate = self
        kingNameField.translatesAutoresizingMaskIntoConstraints = false
        inputContainer.addSubview(kingNameField)

        titleBadgeLabel.text = "爵位"
        titleBadgeLabel.font = Theme.Font.caption
        titleBadgeLabel.textColor = .white
        titleBadgeLabel.backgroundColor = Theme.Color.brand
        titleBadgeLabel.textAlignment = .center
        titleBadgeLabel.layer.cornerRadius = 4
        titleBadgeLabel.layer.masksToBounds = true
        titleBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        inputContainer.addSubview(titleBadgeLabel)

        currentLabel.font = Theme.Font.footnote
        currentLabel.textColor = Theme.Color.textSecondary
        currentLabel.text = "当前称号：--"
        currentLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(currentLabel)

        tipsLabel.font = Theme.Font.caption
        tipsLabel.textColor = Theme.Color.textTertiary
        tipsLabel.numberOfLines = 0
        tipsLabel.text = "正在读取称号信息..."
        tipsLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tipsLabel)

        saveButton.setTitle("保存", for: .normal)
        saveButton.setTitleColor(.white, for: .normal)
        saveButton.titleLabel?.font = Theme.Font.title
        saveButton.backgroundColor = Theme.Color.brand
        saveButton.layer.cornerRadius = Theme.Metric.cornerMedium
        saveButton.isEnabled = false
        saveButton.alpha = 0.5
        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        saveButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(saveButton)

        NSLayoutConstraint.activate([
            fieldTitleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            fieldTitleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),

            inputContainer.topAnchor.constraint(equalTo: fieldTitleLabel.bottomAnchor, constant: 12),
            inputContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            inputContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            inputContainer.heightAnchor.constraint(equalToConstant: 48),

            kingNameField.leadingAnchor.constraint(equalTo: inputContainer.leadingAnchor, constant: 12),
            kingNameField.topAnchor.constraint(equalTo: inputContainer.topAnchor),
            kingNameField.bottomAnchor.constraint(equalTo: inputContainer.bottomAnchor),
            kingNameField.trailingAnchor.constraint(lessThanOrEqualTo: titleBadgeLabel.leadingAnchor, constant: -8),

            titleBadgeLabel.trailingAnchor.constraint(equalTo: inputContainer.trailingAnchor, constant: -4),
            titleBadgeLabel.centerYAnchor.constraint(equalTo: inputContainer.centerYAnchor),
            titleBadgeLabel.widthAnchor.constraint(equalToConstant: 48),
            titleBadgeLabel.heightAnchor.constraint(equalToConstant: 24),

            currentLabel.topAnchor.constraint(equalTo: inputContainer.bottomAnchor, constant: 14),
            currentLabel.leadingAnchor.constraint(equalTo: inputContainer.leadingAnchor),
            currentLabel.trailingAnchor.constraint(equalTo: inputContainer.trailingAnchor),

            tipsLabel.topAnchor.constraint(equalTo: currentLabel.bottomAnchor, constant: 10),
            tipsLabel.leadingAnchor.constraint(equalTo: inputContainer.leadingAnchor),
            tipsLabel.trailingAnchor.constraint(equalTo: inputContainer.trailingAnchor),

            saveButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            saveButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
            saveButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            saveButton.heightAnchor.constraint(equalToConstant: 48)
        ])
    }

    private func loadStatus() {
        showLoading("加载中")
        Task {
            do {
                let value = try await KingNameService.fetchStatus()
                await MainActor.run {
                    self.hideLoading()
                    self.status = value
                    self.apply(value)
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.tipsLabel.text = (error as? LocalizedError)?.errorDescription ?? "称号信息加载失败"
                    self.showError(error)
                }
            }
        }
    }

    private func apply(_ value: KingNameStatus) {
        titleBadgeLabel.text = value.titleName
        currentLabel.text = "当前称号：\(value.currentDisplay)"
        tipsLabel.text = value.tipsText
        kingNameField.isEnabled = value.canEdit
        saveButton.isEnabled = value.canEdit
        saveButton.alpha = value.canEdit ? 1 : 0.5
    }

    @objc private func saveTapped() {
        view.endEditing(true)
        guard let status else { return }
        guard status.canEdit else {
            showToast(status.tipsText)
            return
        }
        let text = kingNameField.text ?? ""
        if let error = KingNameValidator.error(text) {
            showToast(error.message)
            return
        }

        let name = KingNameValidator.normalized(text)
        showLoading("保存中")
        Task {
            do {
                try await KingNameService.save(name)
                await MainActor.run {
                    self.hideLoading()
                    self.status = KingNameStatus(
                        currentKingName: name,
                        titleName: status.titleName,
                        remainingChanges: max(status.remainingChanges - 1, 0),
                        hasKingPrivilege: status.hasKingPrivilege
                    )
                    self.showToast("设置成功")
                    self.onSaved?(name)
                    if let navigationController = self.navigationController {
                        navigationController.popViewController(animated: true)
                    } else {
                        self.dismiss(animated: true)
                    }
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

// MARK: - 输入限制

extension KingNameViewController: UITextFieldDelegate {

    func textField(_ textField: UITextField,
                   shouldChangeCharactersIn range: NSRange,
                   replacementString string: String) -> Bool {
        // 中文输入法在组词阶段(拼音下划线)不能按字符数拦截,
        // 等候选词上屏后再校验,否则打不出字。
        if textField.markedTextRange != nil { return true }
        guard let current = textField.text,
              let swiftRange = Range(range, in: current) else { return true }
        let updated = current.replacingCharacters(in: swiftRange, with: string)
        return updated.count <= KingNameValidator.maxLength
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}
