import UIKit

/// 提现页。对应安卓 `WithdrawActivity`。
///
/// 三星钻余额 → 选择提现方式 → 提交申请 → 成功页。
/// 银行卡提现走新版多银行卡接口(`user/userAccountBank/*`),需要选具体 bankId;
/// 支付宝绑定走 `user/userAccount/bindUserAccount`(仍需短信验证码)。
final class WithdrawViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let availableLabel = UILabel()
    private let rateLabel = UILabel()
    private let amountField = UITextField()
    private let feeLabel = UILabel()
    private let bindButton = WithdrawUI.secondaryButton(title: "绑定支付宝")
    private let hintLabel = UILabel()
    private let submitButton = WithdrawUI.primaryButton(title: "提交提现")
    private let recordsButton = UIButton(type: .system)

    private var methodRows: [WithdrawMethodRow] = []
    private var account: WithdrawAccount?
    private var config = WithdrawConfig()
    private var bankCards: [BankCard] = []
    private var selectedMethod: WithdrawMethod?
    private var selectedBank: BankCard?

    private var configLoaded = false
    private var isLoadingData = false
    private var isSubmitting = false
    private var hasLoadedOnce = false

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "提现"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "说明", style: .plain, target: self, action: #selector(ruleTapped)
        )
        setupUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard AuthManager.shared.isLoggedIn else { return }
        loadAll(showLoader: !hasLoadedOnce)
    }

    // MARK: - UI

    private func setupUI() {
        scrollView.keyboardDismissMode = .onDrag
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 14
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 20),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20)
        ])

        contentStack.addArrangedSubview(makeBalanceCard())
        contentStack.addArrangedSubview(makeAmountSection())

        contentStack.addArrangedSubview(WithdrawUI.sectionTitle("提现方式"))
        let methodStack = UIStackView()
        methodStack.axis = .vertical
        methodStack.spacing = 10
        for method in WithdrawMethod.allCases {
            let row = WithdrawMethodRow(method: method)
            row.tag = method.rawValue
            row.addTarget(self, action: #selector(methodRowTapped(_:)), for: .touchUpInside)
            methodRows.append(row)
            methodStack.addArrangedSubview(row)
        }
        contentStack.addArrangedSubview(methodStack)

        bindButton.addTarget(self, action: #selector(bindTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(bindButton)

        hintLabel.font = Theme.Font.caption
        hintLabel.textColor = Theme.Color.textTertiary
        hintLabel.numberOfLines = 0
        hintLabel.isHidden = true
        contentStack.addArrangedSubview(hintLabel)

        submitButton.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)
        submitButton.isEnabled = false
        submitButton.alpha = 0.4
        contentStack.addArrangedSubview(submitButton)

        recordsButton.setTitle("查看提现记录", for: .normal)
        recordsButton.titleLabel?.font = Theme.Font.footnote
        recordsButton.setTitleColor(Theme.Color.androidAccent, for: .normal)
        recordsButton.addTarget(self, action: #selector(recordsTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(recordsButton)

        let notice = UILabel()
        notice.font = Theme.Font.caption
        notice.textColor = Theme.Color.textTertiary
        notice.numberOfLines = 0
        notice.text = "提现申请提交后需人工审核。提现到账时间为平台处理时间，与 App Store 充值无关。"
        contentStack.addArrangedSubview(notice)

        render()
    }

    private func makeBalanceCard() -> UIView {
        let card = UIView()
        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerLarge

        let title = UILabel()
        title.text = "可提现星钻"
        title.font = Theme.Font.footnote
        title.textColor = Theme.Color.textSecondary

        availableLabel.text = "—"
        availableLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 26, weight: .bold)
        availableLabel.textColor = Theme.Color.androidAccent

        rateLabel.font = Theme.Font.caption
        rateLabel.textColor = Theme.Color.textTertiary
        rateLabel.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [title, availableLabel, rateLabel])
        stack.axis = .vertical
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16)
        ])
        return card
    }

    private func makeAmountSection() -> UIView {
        let title = WithdrawUI.sectionTitle("提现金额")

        amountField.translatesAutoresizingMaskIntoConstraints = false
        amountField.font = UIFont.monospacedDigitSystemFont(ofSize: 20, weight: .semibold)
        amountField.textColor = Theme.Color.textPrimary
        amountField.backgroundColor = Theme.Color.surface
        amountField.layer.cornerRadius = Theme.Metric.cornerMedium
        amountField.keyboardType = .numberPad
        amountField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        amountField.leftViewMode = .always
        amountField.attributedPlaceholder = NSAttributedString(
            string: "输入提现星钻数量",
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
        amountField.inputAccessoryView = WithdrawUI.numericKeyboardToolbar(
            target: self, action: #selector(dismissKeyboard)
        )
        amountField.heightAnchor.constraint(equalToConstant: 48).isActive = true

        let allButton = UIButton(type: .system)
        allButton.setTitle("全部", for: .normal)
        allButton.titleLabel?.font = Theme.Font.footnote
        allButton.setTitleColor(Theme.Color.androidAccent, for: .normal)
        allButton.addTarget(self, action: #selector(allTapped), for: .touchUpInside)
        allButton.setContentHuggingPriority(.required, for: .horizontal)
        allButton.widthAnchor.constraint(equalToConstant: 48).isActive = true

        let amountRow = UIStackView(arrangedSubviews: [amountField, allButton])
        amountRow.axis = .horizontal
        amountRow.spacing = 8
        amountRow.alignment = .center

        feeLabel.font = Theme.Font.caption
        feeLabel.textColor = Theme.Color.textTertiary
        feeLabel.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [title, amountRow, feeLabel])
        stack.axis = .vertical
        stack.spacing = 8
        return stack
    }

    // MARK: - 数据

    private func loadAll(showLoader: Bool) {
        guard !isLoadingData else { return }
        isLoadingData = true
        if showLoader {
            showLoading("加载中")
        }

        Task {
            let config = self.configLoaded ? self.config : await WithdrawService.loadConfig()
            do {
                async let accountTask = WithdrawService.loadAccount()
                async let cardsTask = WithdrawService.loadBankCards()
                let (account, cards) = try await (accountTask, cardsTask)

                await MainActor.run {
                    self.isLoadingData = false
                    self.hasLoadedOnce = true
                    self.config = config
                    self.configLoaded = true
                    self.account = account
                    self.bankCards = cards

                    if let selected = self.selectedBank,
                       !cards.contains(where: { $0.id == selected.id }) {
                        self.selectedBank = nil
                    }
                    if self.selectedMethod == .bank, self.selectedBank == nil {
                        self.selectedBank = cards.first
                    }
                    if showLoader {
                        self.hideLoading()
                    }
                    self.render()
                }
            } catch {
                await MainActor.run {
                    self.isLoadingData = false
                    if showLoader {
                        self.hideLoading()
                    }
                    self.showError(error)
                    self.render()
                }
            }
        }
    }

    private func render() {
        availableLabel.text = account.map { WithdrawFormatter.diamonds($0.diamondNum) } ?? "—"

        if let rate = config.diamondsPerYuan, rate > 0 {
            rateLabel.text = "兑换比例：1 元 = \(WithdrawFormatter.diamonds(rate)) 星钻"
        } else {
            rateLabel.text = "兑换比例以提交时后端校验为准"
        }

        var feeParts: [String] = []
        if let ratio = config.withdrawRatio {
            feeParts.append("手续费 \(WithdrawFormatter.diamonds(ratio))%")
        }
        if let minMoney = config.minMoney {
            feeParts.append("最低提现 \(WithdrawFormatter.money(minMoney)) 元")
        }
        feeLabel.text = feeParts.isEmpty ? "提现规则以提交时后端校验为准" : feeParts.joined(separator: " · ")

        updateMethodRows()
        updateBindAction()

        let canSubmit = account != nil && !isSubmitting
        submitButton.isEnabled = canSubmit
        submitButton.alpha = canSubmit ? 1 : 0.4
    }

    private func updateMethodRows() {
        for row in methodRows {
            switch row.method {
            case .alipay:
                let bound = account?.zfbIsBind ?? false
                if bound {
                    let value = account?.boundAccount(.alipay).map { " \($0)" } ?? ""
                    row.setSubtitle("已绑定\(value)")
                } else {
                    row.setSubtitle("未绑定")
                }
            case .wechat:
                let bound = account?.wxIsBind ?? false
                if bound {
                    let value = account?.boundAccount(.wechat).map { " \($0)" } ?? ""
                    row.setSubtitle("已绑定\(value)")
                } else {
                    row.setSubtitle("未绑定")
                }
            case .bank:
                if let selectedBank {
                    row.setSubtitle("已选择：\(selectedBank.displayTitle)")
                } else if !bankCards.isEmpty {
                    row.setSubtitle("共 \(bankCards.count) 张银行卡")
                } else {
                    row.setSubtitle("未绑定银行卡")
                }
            }
            row.isSelected = row.method == selectedMethod
        }
    }

    private func updateBindAction() {
        guard let method = selectedMethod else {
            bindButton.isHidden = true
            hintLabel.isHidden = true
            return
        }

        bindButton.isHidden = false
        bindButton.isEnabled = true
        bindButton.alpha = 1
        hintLabel.isHidden = true

        switch method {
        case .alipay:
            bindButton.setTitle(account?.zfbIsBind == true ? "更换支付宝账号" : "绑定支付宝", for: .normal)
        case .wechat:
            bindButton.isHidden = true
            if account?.wxIsBind != true {
                hintLabel.text = "微信收款尚未绑定；当前 iOS 版尚未接入微信登录，绑定后可在此提现。"
                hintLabel.isHidden = false
            }
        case .bank:
            bindButton.setTitle(bankCards.isEmpty ? "添加银行卡" : "选择 / 管理银行卡", for: .normal)
        }
    }

    // MARK: - 交互

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    @objc private func allTapped() {
        guard let account else {
            showToast("余额尚未加载完成")
            return
        }
        amountField.text = WithdrawFormatter.diamonds(account.diamondNum)
    }

    @objc private func methodRowTapped(_ sender: WithdrawMethodRow) {
        view.endEditing(true)
        selectedMethod = sender.method
        if sender.method == .bank, selectedBank == nil {
            selectedBank = bankCards.first
        }
        updateMethodRows()
        updateBindAction()
    }

    @objc private func bindTapped() {
        guard let method = selectedMethod else { return }
        switch method {
        case .alipay:
            let controller = AlipayBindViewController(account: account)
            navigationController?.pushViewController(controller, animated: true)
        case .wechat:
            break
        case .bank:
            if bankCards.isEmpty {
                let controller = BankCardFormViewController()
                navigationController?.pushViewController(controller, animated: true)
            } else {
                presentBankSheet()
            }
        }
    }

    private func presentBankSheet() {
        let sheet = UIAlertController(title: "选择银行卡", message: nil, preferredStyle: .actionSheet)

        for card in bankCards {
            let suffix = card.id == selectedBank?.id ? "（当前）" : ""
            sheet.addAction(UIAlertAction(title: card.displayTitle + suffix, style: .default) { [weak self] _ in
                self?.selectedBank = card
                self?.updateMethodRows()
            })
        }
        sheet.addAction(UIAlertAction(title: "管理银行卡", style: .default) { [weak self] _ in
            self?.navigationController?.pushViewController(BankCardListViewController(), animated: true)
        })
        sheet.addAction(UIAlertAction(title: "添加银行卡", style: .default) { [weak self] _ in
            self?.navigationController?.pushViewController(BankCardFormViewController(), animated: true)
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))

        if let popover = sheet.popoverPresentationController {
            popover.sourceView = bindButton
            popover.sourceRect = bindButton.bounds
        }
        present(sheet, animated: true)
    }

    @objc private func recordsTapped() {
        navigationController?.pushViewController(WithdrawRecordsViewController(), animated: true)
    }

    @objc private func ruleTapped() {
        guard let text = config.ruleURL,
              let url = URL(string: text),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            showToast("暂无提现说明")
            return
        }
        navigationController?.pushViewController(WithdrawRuleViewController(url: url), animated: true)
    }

    @objc private func submitTapped() {
        view.endEditing(true)
        guard !isSubmitting else { return }

        if let error = WithdrawFormValidator.validateMethod(
            selectedMethod,
            account: account,
            selectedBankId: selectedBank?.id
        ) {
            showToast(error.localizedDescription)
            return
        }

        guard let method = selectedMethod else { return }
        let rawAmount = amountField.text ?? ""
        if let error = WithdrawFormValidator.validateAmount(
            rawAmount,
            availableDiamonds: account?.diamondNum ?? 0,
            config: config
        ) {
            showToast(error.localizedDescription)
            return
        }
        guard let amount = Double(rawAmount.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            showToast("请输入正确的提现金额")
            return
        }

        isSubmitting = true
        render()
        showLoading("提交中")

        Task {
            do {
                try await WithdrawService.applyWithdraw(
                    method: method,
                    diamonds: amount,
                    bankId: method == .bank ? selectedBank?.id : nil
                )

                let money: Double? = {
                    guard let rate = config.diamondsPerYuan, rate > 0 else { return nil }
                    return amount / rate
                }()

                await MainActor.run {
                    self.hideLoading()
                    self.showSuccess(method: method, diamonds: amount, money: money)
                }
            } catch {
                await MainActor.run {
                    self.isSubmitting = false
                    self.hideLoading()
                    self.showError(error)
                    self.render()
                    self.loadAll(showLoader: false)
                }
            }
        }
    }

    private func showSuccess(method: WithdrawMethod, diamonds: Double, money: Double?) {
        let success = WithdrawSuccessViewController(method: method,
                                                    diamonds: diamonds,
                                                    money: money)
        guard let navigationController else {
            present(UINavigationController(rootViewController: success), animated: true)
            return
        }
        if let walletIndex = navigationController.viewControllers.firstIndex(where: { $0 is WalletViewController }) {
            var stack = Array(navigationController.viewControllers.prefix(walletIndex + 1))
            stack.append(success)
            navigationController.setViewControllers(stack, animated: true)
        } else {
            navigationController.pushViewController(success, animated: true)
        }
    }
}
