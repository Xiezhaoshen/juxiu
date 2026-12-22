import UIKit

/// 添加 / 编辑银行卡。
///
/// 字段对齐后端 `UserAccountBank` 与安卓 `BindingBankPayActivity`:
/// 持卡人姓名 / 银行名称 / 银行卡号 / 开户行。
final class BankCardFormViewController: BaseViewController {

    private let existingCard: BankCard?
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let holderField = WithdrawUI.textField(placeholder: "持卡人姓名")
    private let bankField = WithdrawUI.textField(placeholder: "银行名称，如 中国工商银行")
    private let numberField = WithdrawUI.textField(placeholder: "银行卡号", keyboard: .numberPad)
    private let openingField = WithdrawUI.textField(placeholder: "开户行，如 某某支行")
    private let saveButton = WithdrawUI.primaryButton(title: "保存")

    init(card: BankCard? = nil) {
        existingCard = card
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = existingCard == nil ? "添加银行卡" : "编辑银行卡"
        setupUI()
        fill()
    }

    private func setupUI() {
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

        holderField.autocapitalizationType = .none
        bankField.autocapitalizationType = .none
        openingField.autocapitalizationType = .none
        numberField.inputAccessoryView = WithdrawUI.numericKeyboardToolbar(
            target: self, action: #selector(dismissKeyboard)
        )

        contentStack.addArrangedSubview(holderField)
        contentStack.addArrangedSubview(bankField)
        contentStack.addArrangedSubview(numberField)
        contentStack.addArrangedSubview(openingField)

        let hint = UILabel()
        hint.font = Theme.Font.caption
        hint.textColor = Theme.Color.textTertiary
        hint.numberOfLines = 0
        hint.text = "请确保持卡人姓名、银行卡号与开户行信息准确，否则可能影响提现到账。"
        contentStack.addArrangedSubview(hint)

        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(saveButton)
    }

    private func fill() {
        guard let card = existingCard else { return }
        holderField.text = card.cardRealName
        bankField.text = card.cardBankName
        numberField.text = card.cardBankNo
        openingField.text = card.cardBankOpening
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    @objc private func saveTapped() {
        view.endEditing(true)
        let holder = (holderField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let bankName = (bankField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let number = (numberField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let opening = (openingField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        guard !holder.isEmpty else {
            showToast("请输入持卡人姓名")
            return
        }
        guard !bankName.isEmpty else {
            showToast("请输入银行名称")
            return
        }
        guard !number.isEmpty else {
            showToast("请输入银行卡号")
            return
        }
        if let problem = BankCardValidator.validate(number) {
            showToast(problem)
            return
        }
        guard !opening.isEmpty else {
            showToast("请输入开户行")
            return
        }

        let normalizedNumber = number.filter { !$0.isWhitespace && $0 != "-" }
        let card: BankCard
        if let existingCard {
            card = BankCard(id: existingCard.id,
                            userId: existingCard.userId,
                            cardRealName: holder,
                            cardBankName: bankName,
                            cardBankNo: normalizedNumber,
                            cardBankOpening: opening,
                            createTime: existingCard.createTime)
        } else {
            card = BankCard(id: "",
                            cardRealName: holder,
                            cardBankName: bankName,
                            cardBankNo: normalizedNumber,
                            cardBankOpening: opening)
        }

        showLoading("保存中")
        Task {
            do {
                if existingCard == nil {
                    try await WithdrawService.addBankCard(card)
                } else {
                    try await WithdrawService.updateBankCard(card)
                }
                await MainActor.run {
                    self.hideLoading()
                    self.showToast("保存成功")
                    self.navigationController?.popViewController(animated: true)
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
