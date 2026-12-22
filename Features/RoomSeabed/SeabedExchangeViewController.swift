import UIKit

/// 露珠兑换：赠送探险礼物（`giftType = 6`）后由后端换成露珠。
///
/// 入口：主游戏页「兑换露珠」。
final class SeabedExchangeViewController: BaseViewController {

    private let roomId: String
    private var anchorUserId: String?
    private let onDewReceived: ((SeabedReceiveDewResponse) -> Void)?

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let giftIconView = UIImageView()
    private let giftNameLabel = UILabel()
    private let giftPriceLabel = UILabel()
    private let quantityControl = UISegmentedControl(items: ["1", "10", "100"])
    private let customButton = UIButton(type: .system)
    private let quantityLabel = UILabel()
    private let totalLabel = UILabel()
    private let submitButton = UIButton(type: .system)

    private var goods: SeabedGoods?
    private var quantity = 1
    private var isSubmitting = false

    init(roomId: String,
         anchorUserId: String?,
         onDewReceived: ((SeabedReceiveDewResponse) -> Void)? = nil) {
        self.roomId = roomId
        self.anchorUserId = anchorUserId
        self.onDewReceived = onDewReceived
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "兑换露珠"
        setupUI()
        loadGoods()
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
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor,
                                                  constant: Theme.Metric.horizontalInset),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor,
                                                   constant: -Theme.Metric.horizontalInset)
        ])

        let hintLabel = UILabel()
        hintLabel.text = "赠送探险礼物可获得海洋露珠，获得的露珠数量以服务端结算为准。"
        hintLabel.font = Theme.Font.footnote
        hintLabel.textColor = Theme.Color.textSecondary
        hintLabel.numberOfLines = 0
        contentStack.addArrangedSubview(hintLabel)

        contentStack.addArrangedSubview(makeGiftCard())

        let quantityTitle = UILabel()
        quantityTitle.text = "赠送数量"
        quantityTitle.font = Theme.Font.caption
        quantityTitle.textColor = Theme.Color.textTertiary

        quantityControl.selectedSegmentIndex = 0
        quantityControl.backgroundColor = Theme.Color.surface
        quantityControl.selectedSegmentTintColor = Theme.Color.surfaceElevated
        quantityControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        quantityControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textPrimary], for: .selected)
        quantityControl.addTarget(self, action: #selector(quantityChanged), for: .valueChanged)

        customButton.setTitle("自定义", for: .normal)
        customButton.titleLabel?.font = Theme.Font.caption
        customButton.setTitleColor(Theme.Color.textPrimary, for: .normal)
        customButton.backgroundColor = Theme.Color.surfaceElevated
        customButton.layer.cornerRadius = Theme.Metric.cornerSmall
        customButton.addTarget(self, action: #selector(customTapped), for: .touchUpInside)
        customButton.translatesAutoresizingMaskIntoConstraints = false
        customButton.widthAnchor.constraint(equalToConstant: 72).isActive = true

        let quantityRow = UIStackView(arrangedSubviews: [quantityControl, customButton])
        quantityRow.axis = .horizontal
        quantityRow.alignment = .center
        quantityRow.spacing = 8

        contentStack.addArrangedSubview(quantityTitle)
        contentStack.addArrangedSubview(quantityRow)

        quantityLabel.font = Theme.Font.footnote
        quantityLabel.textColor = Theme.Color.textSecondary
        contentStack.addArrangedSubview(quantityLabel)

        totalLabel.font = Theme.Font.bodyMedium
        totalLabel.textColor = Theme.Color.gold
        totalLabel.numberOfLines = 0
        contentStack.addArrangedSubview(totalLabel)

        submitButton.setTitle("赠送并领取露珠", for: .normal)
        submitButton.titleLabel?.font = Theme.Font.bodyMedium
        submitButton.setTitleColor(.white, for: .normal)
        submitButton.setTitleColor(Theme.Color.textTertiary, for: .disabled)
        submitButton.backgroundColor = Theme.Color.brand
        submitButton.layer.cornerRadius = Theme.Metric.cornerMedium
        submitButton.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)
        submitButton.translatesAutoresizingMaskIntoConstraints = false
        submitButton.heightAnchor.constraint(equalToConstant: 46).isActive = true
        contentStack.addArrangedSubview(submitButton)

        updateTotalLabel()
        updateSubmitState()
    }

    private func makeGiftCard() -> UIView {
        let card = UIView()
        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = 14
        card.translatesAutoresizingMaskIntoConstraints = false

        giftIconView.contentMode = .scaleAspectFit
        giftIconView.clipsToBounds = true
        giftIconView.layer.cornerRadius = 10
        giftIconView.backgroundColor = Theme.Color.surfaceElevated
        giftIconView.image = UIImage(systemName: "gift")
        giftIconView.tintColor = Theme.Color.textTertiary
        giftIconView.translatesAutoresizingMaskIntoConstraints = false

        giftNameLabel.font = Theme.Font.bodyMedium
        giftNameLabel.textColor = Theme.Color.textPrimary
        giftNameLabel.text = "正在加载探险礼物…"
        giftNameLabel.numberOfLines = 2

        giftPriceLabel.font = Theme.Font.footnote
        giftPriceLabel.textColor = Theme.Color.gold
        giftPriceLabel.numberOfLines = 0

        let infoStack = UIStackView(arrangedSubviews: [giftNameLabel, giftPriceLabel])
        infoStack.axis = .vertical
        infoStack.alignment = .leading
        infoStack.spacing = 4

        let row = UIStackView(arrangedSubviews: [giftIconView, infoStack])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(row)

        NSLayoutConstraint.activate([
            giftIconView.widthAnchor.constraint(equalToConstant: 80),
            giftIconView.heightAnchor.constraint(equalToConstant: 80),

            row.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            row.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14),
            row.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14)
        ])
        return card
    }

    private func loadGoods() {
        showLoading("加载礼物")
        Task {
            do {
                let result = try await RoomSeabedService.fetchGoods()
                await MainActor.run {
                    self.hideLoading()
                    self.goods = result
                    self.giftNameLabel.text = result.name
                    self.giftPriceLabel.text = "价格：\(SeabedFormatter.amount(result.price)) 星币/个礼物"
                    self.giftIconView.setImage(url: result.imageURL.flatMap(URL.init(string:)),
                                               placeholder: UIImage(systemName: "gift"))
                    self.updateTotalLabel()
                    self.updateSubmitState()
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                    self.giftNameLabel.text = "暂无可用探险礼物"
                    self.updateSubmitState()
                }
            }
        }
    }

    @objc private func quantityChanged() {
        let options = [1, 10, 100]
        guard options.indices.contains(quantityControl.selectedSegmentIndex) else { return }
        quantity = options[quantityControl.selectedSegmentIndex]
        updateTotalLabel()
    }

    @objc private func customTapped() {
        guard !isSubmitting else { return }
        let alert = UIAlertController(title: "自定义数量",
                                      message: "请输入 1-\(SeabedExchangeValidator.maxQuantity) 的整数",
                                      preferredStyle: .alert)
        alert.addTextField { [weak self] field in
            field.keyboardType = .numberPad
            field.placeholder = "例如 5"
            if let quantity = self?.quantity, quantity > 0 {
                field.text = "\(quantity)"
            }
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let text = alert?.textFields?.first?.text ?? ""
            guard let value = SeabedExchangeValidator.parseQuantity(text) else {
                self.showToast("请输入 1-\(SeabedExchangeValidator.maxQuantity) 的整数")
                return
            }
            self.quantity = value
            self.quantityControl.selectedSegmentIndex = UISegmentedControl.noSegment
            self.updateTotalLabel()
        })
        present(alert, animated: true)
    }

    @objc private func submitTapped() {
        guard !isSubmitting else { return }
        guard let goods else {
            showToast("探险礼物尚未加载完成")
            return
        }
        guard quantity >= 1, quantity <= SeabedExchangeValidator.maxQuantity else {
            showToast("请输入 1-\(SeabedExchangeValidator.maxQuantity) 的整数")
            return
        }
        guard !goods.id.isEmpty else {
            showToast("探险礼物信息异常")
            return
        }

        isSubmitting = true
        updateSubmitState()
        submitButton.setTitle("赠送中…", for: .normal)

        let targetRoomId = roomId
        let targetGoodsId = goods.id
        let targetQuantity = quantity
        let knownAnchor = anchorUserId

        Task {
            var targetAnchor = knownAnchor
            if targetAnchor == nil || targetAnchor?.isEmpty == true {
                do {
                    targetAnchor = try await RoomSeabedService.resolveAnchorUserId(roomId: targetRoomId)
                } catch {
                    targetAnchor = nil
                }
            }
            guard let targetAnchor, !targetAnchor.isEmpty else {
                await MainActor.run {
                    self.isSubmitting = false
                    self.submitButton.setTitle("赠送并领取露珠", for: .normal)
                    self.updateSubmitState()
                    self.showToast("暂时无法获取主播信息，请稍后重试")
                }
                return
            }

            do {
                let response = try await RoomSeabedService.receiveDew(
                    goodsId: targetGoodsId,
                    goodsNum: targetQuantity,
                    toUserId: targetAnchor,
                    directId: targetRoomId
                )
                await MainActor.run {
                    self.anchorUserId = targetAnchor
                    self.isSubmitting = false
                    self.submitButton.setTitle("赠送并领取露珠", for: .normal)
                    if let onDewReceived = self.onDewReceived {
                        onDewReceived(response)
                    } else {
                        self.showToast("赠送成功，获得 \(response.dewNum) 露珠")
                    }
                    self.close()
                }
            } catch {
                await MainActor.run {
                    self.isSubmitting = false
                    self.submitButton.setTitle("赠送并领取露珠", for: .normal)
                    self.updateSubmitState()
                    self.showError(error)
                }
            }
        }
    }

    private func updateTotalLabel() {
        quantityLabel.text = "当前数量：\(quantity)"
        guard let goods else {
            totalLabel.text = "礼物加载完成后显示预计消耗"
            return
        }
        let total = SeabedExchangeValidator.totalPrice(unitPrice: goods.price, quantity: quantity)
        totalLabel.text = "预计消耗 \(SeabedFormatter.amount(total)) 星币"
    }

    private func updateSubmitState() {
        let enabled = goods != nil && !isSubmitting
        submitButton.isEnabled = enabled
        submitButton.alpha = enabled ? 1 : 0.55
    }

    private func close() {
        if let navigationController, navigationController.viewControllers.count > 1 {
            navigationController.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }
}
