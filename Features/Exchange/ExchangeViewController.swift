import UIKit

/// 钻石 / 星钻兑换金币。对应安卓 `ExchangeRoseActivity`(type=1/2)。
/// 入口:钱包 → 兑换;成功页用系统弹窗提示。
final class ExchangeViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let modeControl = UISegmentedControl(items: ExchangeKind.allCases.map(\.title))
    private let balanceTitleLabel = UILabel()
    private let balanceLabel = UILabel()
    private let amountField = UITextField()
    private let hintLabel = UILabel()
    private let gridLayout = UICollectionViewFlowLayout()
    private var collectionView: UICollectionView!
    private let exchangeButton = WithdrawUI.primaryButton(title: "立即兑换")

    private var kind: ExchangeKind = .starDiamond
    private var options: [ExchangeOption] = []
    private var selectedIndex: Int?
    private var balance: Double = 0
    private var rate: Double?
    private var isSubmitting = false
    private var isLoading = false
    private var hasLoadedOnce = false

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "兑换"
        setupUI()
        loadAll(showLoader: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard hasLoadedOnce, !isLoading else { return }
        Task { await refreshBalance() }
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

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16)
        ])

        modeControl.selectedSegmentIndex = kind == .diamond ? 0 : 1
        modeControl.selectedSegmentTintColor = Theme.Color.brand
        modeControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        modeControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        modeControl.addTarget(self, action: #selector(modeChanged), for: .valueChanged)
        contentStack.addArrangedSubview(modeControl)

        let balanceCard = UIView()
        balanceCard.backgroundColor = Theme.Color.surface
        balanceCard.layer.cornerRadius = Theme.Metric.cornerLarge
        let titleLabel = balanceTitleLabel
        titleLabel.text = "\(kind.unitName)余额"
        titleLabel.font = Theme.Font.footnote
        titleLabel.textColor = Theme.Color.textSecondary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        balanceLabel.text = "—"
        balanceLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 26, weight: .bold)
        balanceLabel.textColor = Theme.Color.androidAccent
        balanceLabel.translatesAutoresizingMaskIntoConstraints = false
        balanceCard.addSubview(titleLabel)
        balanceCard.addSubview(balanceLabel)
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: balanceCard.topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: balanceCard.leadingAnchor, constant: 16),
            balanceLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            balanceLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            balanceLabel.bottomAnchor.constraint(equalTo: balanceCard.bottomAnchor, constant: -14)
        ])
        contentStack.addArrangedSubview(balanceCard)

        amountField.font = UIFont.monospacedDigitSystemFont(ofSize: 20, weight: .semibold)
        amountField.textColor = Theme.Color.textPrimary
        amountField.backgroundColor = Theme.Color.surface
        amountField.layer.cornerRadius = Theme.Metric.cornerMedium
        amountField.keyboardType = .numberPad
        amountField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        amountField.leftViewMode = .always
        amountField.attributedPlaceholder = NSAttributedString(
            string: "输入\(kind.unitName)数量",
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
        amountField.inputAccessoryView = WithdrawUI.numericKeyboardToolbar(
            target: self, action: #selector(dismissKeyboard)
        )
        amountField.addTarget(self, action: #selector(amountChanged), for: .editingChanged)
        amountField.heightAnchor.constraint(equalToConstant: 48).isActive = true

        let allButton = UIButton(type: .system)
        allButton.setTitle("全部", for: .normal)
        allButton.titleLabel?.font = Theme.Font.footnote
        allButton.setTitleColor(Theme.Color.androidAccent, for: .normal)
        allButton.addTarget(self, action: #selector(allTapped), for: .touchUpInside)
        allButton.widthAnchor.constraint(equalToConstant: 48).isActive = true

        let fieldRow = UIStackView(arrangedSubviews: [amountField, allButton])
        fieldRow.axis = .horizontal
        fieldRow.spacing = 8
        fieldRow.alignment = .center
        contentStack.addArrangedSubview(fieldRow)

        hintLabel.font = Theme.Font.caption
        hintLabel.textColor = Theme.Color.textTertiary
        hintLabel.numberOfLines = 0
        hintLabel.text = "起兑数量：\(ExchangeFormValidator.minimum) \(kind.unitName)"
        contentStack.addArrangedSubview(hintLabel)

        contentStack.addArrangedSubview(WithdrawUI.sectionTitle("快捷档位"))

        gridLayout.minimumLineSpacing = 10
        gridLayout.minimumInteritemSpacing = 10
        gridLayout.sectionInset = .zero
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: gridLayout)
        collectionView.backgroundColor = .clear
        collectionView.isScrollEnabled = false
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(ExchangeOptionCell.self,
                                forCellWithReuseIdentifier: ExchangeOptionCell.reuseID)
        collectionView.heightAnchor.constraint(equalToConstant: 180).isActive = true
        contentStack.addArrangedSubview(collectionView)

        exchangeButton.addTarget(self, action: #selector(exchangeTapped), for: .touchUpInside)
        exchangeButton.isEnabled = false
        exchangeButton.alpha = 0.4
        contentStack.addArrangedSubview(exchangeButton)
    }

    // MARK: - 数据

    private func loadAll(showLoader: Bool) {
        guard AuthManager.shared.isLoggedIn else {
            if showLoader { navigationItem.title = "兑换" }
            return
        }
        guard !isLoading else { return }
        isLoading = true
        if showLoader { showLoading("加载中") }

        Task {
            async let optionsTask = ExchangeService.loadOptions()
            async let balanceTask = ExchangeService.loadBalance(kind: kind)
            async let rateTask = ExchangeService.loadRate()

            do {
                let options = try await optionsTask
                let balance = try await balanceTask
                let rate = await rateTask
                await MainActor.run {
                    self.isLoading = false
                    self.hasLoadedOnce = true
                    self.options = options
                    self.balance = balance
                    self.rate = rate
                    if showLoader { self.hideLoading() }
                    self.collectionView.reloadData()
                    self.render()
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    if showLoader { self.hideLoading() }
                    self.showError(error)
                    self.render()
                }
            }
        }
    }

    private func refreshBalance() async {
        do {
            let balance = try await ExchangeService.loadBalance(kind: kind)
            await MainActor.run {
                self.balance = balance
                self.render()
            }
        } catch {
            Log.warn("刷新星钻余额失败:\((error as? LocalizedError)?.errorDescription ?? "")")
        }
    }

    private func render() {
        balanceLabel.text = "\(ExchangeFormatter.number(balance))"
        balanceTitleLabel.text = "\(kind.unitName)余额"
        if let rate, rate > 0 {
            hintLabel.text = "1 \(kind.unitName) = \(ExchangeFormatter.number(rate)) 金币 · 起兑数量：\(ExchangeFormValidator.minimum) \(kind.unitName)"
        } else {
            hintLabel.text = "起兑数量：\(ExchangeFormValidator.minimum) \(kind.unitName)"
        }
        let enabled = !isSubmitting && !options.isEmpty
        exchangeButton.isEnabled = enabled
        exchangeButton.alpha = enabled ? 1 : 0.4
    }

    // MARK: - 交互

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    @objc private func modeChanged() {
        let newKind = ExchangeKind(rawValue: modeControl.selectedSegmentIndex) ?? .starDiamond
        guard newKind != kind else { return }
        kind = newKind
        selectedIndex = nil
        amountField.text = ""
        balance = 0
        amountField.attributedPlaceholder = NSAttributedString(
            string: "输入\(kind.unitName)数量",
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
        collectionView?.reloadData()
        render()
        Task { await refreshBalance() }
    }

    @objc private func amountChanged() {
        if !(amountField.text ?? "").isEmpty { selectedIndex = nil }
        collectionView.reloadData()
    }

    @objc private func allTapped() {
        amountField.text = ExchangeFormatter.number(balance)
        selectedIndex = nil
        collectionView.reloadData()
    }

    @objc private func exchangeTapped() {
        view.endEditing(true)
        guard !isSubmitting else { return }

        let raw = (amountField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let diamonds: Double

        if let selected = selectedIndex, options.indices.contains(selected) {
            let option = options[selected]
            if let error = ExchangeFormValidator.validate(option: option, available: balance) {
                showToast(error.localizedDescription)
                return
            }
            diamonds = option.price
        } else {
            if let error = ExchangeFormValidator.validate(raw, available: balance) {
                showToast(error.localizedDescription)
                return
            }
            guard let value = Double(raw) else {
                showToast("请输入正确的兑换数量")
                return
            }
            diamonds = value
        }

        let expected = rate.map { ExchangeFormatter.number(diamonds * $0) } ?? "按后端比例计算"
        let alert = UIAlertController(
            title: "确认兑换",
            message: "消耗 \(ExchangeFormatter.number(diamonds)) \(kind.unitName)，预计获得 \(expected) 金币",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确认兑换", style: .default) { [weak self] _ in
            self?.submit(diamonds: diamonds)
        })
        present(alert, animated: true)
    }

    private func submit(diamonds: Double) {
        isSubmitting = true
        render()
        showLoading("兑换中")

        Task {
            do {
                try await ExchangeService.exchange(kind: kind, diamonds: diamonds)
                do {
                    let balance = try await ExchangeService.loadBalance(kind: kind)
                    await MainActor.run {
                        self.balance = balance
                        self.isSubmitting = false
                        self.hideLoading()
                        self.showToast("兑换成功")
                        self.amountField.text = ""
                        self.selectedIndex = nil
                        self.collectionView.reloadData()
                        self.render()
                    }
                } catch {
                    await MainActor.run {
                        self.isSubmitting = false
                        self.hideLoading()
                        self.showToast("兑换成功")
                        self.amountField.text = ""
                        self.selectedIndex = nil
                        self.collectionView.reloadData()
                        self.render()
                    }
                }
            } catch {
                await MainActor.run {
                    self.isSubmitting = false
                    self.hideLoading()
                    self.showError(error)
                    self.render()
                }
            }
        }
    }
}

// MARK: - 档位

extension ExchangeViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        options.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ExchangeOptionCell.reuseID,
                                                    for: indexPath)
        if let cell = cell as? ExchangeOptionCell, options.indices.contains(indexPath.item) {
            cell.configure(with: options[indexPath.item],
                           selected: selectedIndex == indexPath.item)
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard options.indices.contains(indexPath.item) else { return }
        if selectedIndex == indexPath.item {
            selectedIndex = nil
        } else {
            selectedIndex = indexPath.item
            amountField.text = ExchangeFormatter.number(options[indexPath.item].price)
        }
        view.endEditing(true)
        collectionView.reloadData()
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let spacing: CGFloat = 10
        let width = floor((collectionView.bounds.width - spacing * 2) / 3)
        return CGSize(width: max(width, 1), height: 80)
    }
}

private final class ExchangeOptionCell: UICollectionViewCell {

    static let reuseID = "ExchangeOptionCell"

    private let receiveLabel = UILabel()
    private let costLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.cornerRadius = Theme.Metric.cornerMedium
        contentView.layer.borderWidth = 1
        contentView.backgroundColor = Theme.Color.surface

        receiveLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        receiveLabel.textColor = Theme.Color.gold
        receiveLabel.textAlignment = .center
        receiveLabel.translatesAutoresizingMaskIntoConstraints = false

        costLabel.font = Theme.Font.caption
        costLabel.textColor = Theme.Color.textSecondary
        costLabel.textAlignment = .center
        costLabel.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(receiveLabel)
        contentView.addSubview(costLabel)
        NSLayoutConstraint.activate([
            receiveLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            receiveLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor, constant: -10),
            costLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            costLabel.topAnchor.constraint(equalTo: receiveLabel.bottomAnchor, constant: 6)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with option: ExchangeOption, selected: Bool) {
        receiveLabel.text = option.receiveText
        costLabel.text = option.costText
        contentView.layer.borderColor = (selected
            ? Theme.Color.androidAccent
            : Theme.Color.separator).cgColor
        contentView.backgroundColor = selected
            ? Theme.Color.androidAccent.withAlphaComponent(0.12)
            : Theme.Color.surface
    }
}
