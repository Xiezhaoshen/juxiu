import UIKit

/// 注销账号。
///
/// 流程:查状态 → 未申请/未通过时选择原因 → 二次确认 → 提交 → 刷新状态。
///
/// 三个刻意的约束:
/// 1. **不做「一键注销」**:必须选中原因,且要二次确认
/// 2. **审核中不给「撤销」按钮** —— 后端没有这个接口,假装有会误导用户
/// 3. 提交成功后**不自动登出**:后端只是受理申请,账号仍可正常使用
final class AccountDeletionViewController: BaseViewController {

    private let statusCard = UIView()
    private let statusTitle = UILabel()
    private let statusDetail = UILabel()
    private let reasonStack = UIStackView()
    private let otherField = UITextField()
    private let submitButton = UIButton(type: .system)
    private let applySection = UIStackView()

    private var status: AccountDeletionStatus?
    private var reasons: [CancelReason] = []
    private var selectedReasonIndex: Int?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "注销账号"
        setupUI()
        Task { await load() }
    }

    // MARK: - 构建

    private func setupUI() {
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        let outer = UIStackView()
        outer.axis = .vertical
        outer.spacing = 16
        outer.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(outer)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            outer.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            outer.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            outer.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            outer.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20)
        ])

        buildStatusCard()
        outer.addArrangedSubview(statusCard)
        outer.addArrangedSubview(applySection)

        // ---- 申请区 ----
        applySection.axis = .vertical
        applySection.spacing = 12

        let reasonTitle = UILabel()
        reasonTitle.text = "注销原因"
        reasonTitle.font = Theme.Font.bodyMedium
        reasonTitle.textColor = Theme.Color.textPrimary
        applySection.addArrangedSubview(reasonTitle)

        reasonStack.axis = .vertical
        reasonStack.spacing = 0
        applySection.addArrangedSubview(reasonStack)

        otherField.placeholder = "其他原因(选填)"
        otherField.font = Theme.Font.body
        otherField.textColor = Theme.Color.textPrimary
        otherField.backgroundColor = Theme.Color.surface
        otherField.layer.cornerRadius = Theme.Metric.cornerMedium
        otherField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        otherField.leftViewMode = .always
        otherField.heightAnchor.constraint(equalToConstant: 44).isActive = true
        otherField.attributedPlaceholder = NSAttributedString(
            string: "其他原因(选填)",
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
        applySection.addArrangedSubview(otherField)

        submitButton.setTitle("提交注销申请", for: .normal)
        submitButton.titleLabel?.font = Theme.Font.title
        submitButton.setTitleColor(.white, for: .normal)
        submitButton.backgroundColor = Theme.Color.live
        submitButton.layer.cornerRadius = 24
        submitButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        submitButton.addTarget(self, action: #selector(submit), for: .touchUpInside)
        applySection.addArrangedSubview(submitButton)

        let hint = UILabel()
        hint.font = Theme.Font.caption
        hint.textColor = Theme.Color.textTertiary
        hint.numberOfLines = 0
        hint.text = """
        提交后账号进入人工审核。审核通过后账号会进入冷静期,
        期间可正常登录,冷静期结束后数据将永久删除且无法恢复。
        """
        applySection.addArrangedSubview(hint)

        outer.setCustomSpacing(20, after: statusCard)
    }

    private func buildStatusCard() {
        statusCard.backgroundColor = Theme.Color.surface
        statusCard.layer.cornerRadius = Theme.Metric.cornerLarge

        statusTitle.font = Theme.Font.bodyMedium
        statusTitle.textColor = Theme.Color.textPrimary
        statusTitle.numberOfLines = 0
        statusTitle.translatesAutoresizingMaskIntoConstraints = false
        statusCard.addSubview(statusTitle)

        statusDetail.font = Theme.Font.caption
        statusDetail.textColor = Theme.Color.textSecondary
        statusDetail.numberOfLines = 0
        statusDetail.translatesAutoresizingMaskIntoConstraints = false
        statusCard.addSubview(statusDetail)

        NSLayoutConstraint.activate([
            statusTitle.topAnchor.constraint(equalTo: statusCard.topAnchor, constant: 16),
            statusTitle.leadingAnchor.constraint(equalTo: statusCard.leadingAnchor, constant: 16),
            statusTitle.trailingAnchor.constraint(equalTo: statusCard.trailingAnchor, constant: -16),

            statusDetail.topAnchor.constraint(equalTo: statusTitle.bottomAnchor, constant: 8),
            statusDetail.leadingAnchor.constraint(equalTo: statusTitle.leadingAnchor),
            statusDetail.trailingAnchor.constraint(equalTo: statusTitle.trailingAnchor),
            statusDetail.bottomAnchor.constraint(equalTo: statusCard.bottomAnchor, constant: -16)
        ])
    }

    // MARK: - 数据

    private func load() async {
        do {
            async let statusResult = AccountDeletionService.fetchStatus()
            async let reasonsResult = AccountDeletionService.fetchReasons()

            let loadedStatus = try await statusResult
            let loadedReasons = (try? await reasonsResult) ?? []

            await MainActor.run {
                self.status = loadedStatus
                self.reasons = loadedReasons
                render()
            }
        } catch {
            await MainActor.run { showError(error) }
        }
    }

    private func render() {
        let current = status
        statusTitle.text = current?.title ?? "未申请注销"
        statusDetail.text = current?.detail ?? AccountDeletionStatus(JSONObject([:])).detail

        // 只有「未申请」或「审核未通过」才显示申请区
        let canApply = current?.canApply ?? true
        applySection.isHidden = !canApply
        guard canApply else { return }

        buildReasonRows()
    }

    private func buildReasonRows() {
        reasonStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        for (index, reason) in reasons.enumerated() {
            let button = UIButton(type: .system)
            button.tag = index
            button.heightAnchor.constraint(equalToConstant: 44).isActive = true
            button.addTarget(self, action: #selector(reasonTapped(_:)), for: .touchUpInside)

            let label = UILabel()
            label.text = reason.name
            label.font = Theme.Font.body
            label.textColor = Theme.Color.textPrimary
            label.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(label)

            let check = UIImageView(image: UIImage(systemName: "circle"))
            check.tintColor = Theme.Color.textTertiary
            check.tag = 1000
            check.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(check)

            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 4),
                label.centerYAnchor.constraint(equalTo: button.centerYAnchor),
                check.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -4),
                check.centerYAnchor.constraint(equalTo: button.centerYAnchor),
                check.widthAnchor.constraint(equalToConstant: 18),
                check.heightAnchor.constraint(equalToConstant: 18)
            ])

            reasonStack.addArrangedSubview(button)
        }

        refreshReasonSelection()
    }

    private func refreshReasonSelection() {
        for (index, view) in reasonStack.arrangedSubviews.enumerated() {
            guard let button = view as? UIButton,
                  let check = button.viewWithTag(1000) as? UIImageView else { continue }
            let selected = (index == selectedReasonIndex)
            check.image = UIImage(systemName: selected ? "largecircle.fill.circle" : "circle")
            check.tintColor = selected ? Theme.Color.brand : Theme.Color.textTertiary
        }
    }

    // MARK: - 交互

    @objc private func reasonTapped(_ sender: UIButton) {
        selectedReasonIndex = sender.tag
        refreshReasonSelection()
    }

    @objc private func submit() {
        view.endEditing(true)

        guard let index = selectedReasonIndex, reasons.indices.contains(index) else {
            showToast("请选择注销原因")
            return
        }

        let reason = reasons[index]
        let extra = otherField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        // 二次确认。注销是不可逆操作,一次点击就提交太轻了。
        let alert = UIAlertController(
            title: "确认提交注销申请?",
            message: "原因:\(reason.name)\(extra.isEmpty ? "" : "(\(extra))")\n提交后需人工审核,审核期间账号仍可使用。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "再想想", style: .cancel))
        alert.addAction(UIAlertAction(title: "确认提交", style: .destructive) { [weak self] _ in
            self?.performSubmit(cancelId: reason.id, reason: extra)
        })
        present(alert, animated: true)
    }

    private func performSubmit(cancelId: String, reason: String) {
        showLoading("提交中")
        Task {
            do {
                try await AccountDeletionService.apply(cancelId: cancelId, reason: reason)
                await MainActor.run {
                    hideLoading()
                    showToast("申请已提交")
                    selectedReasonIndex = nil
                    Task { await load() }
                }
            } catch {
                await MainActor.run {
                    hideLoading()
                    showError(error)
                }
            }
        }
    }
}
