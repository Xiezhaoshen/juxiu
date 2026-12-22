import UIKit

/// 商品详情/购买面板。对应安卓 `DressDetailsDialog`:
/// 选价格档位后调 `goods/goods/buyGoods`(goodsId + priceId)。
/// 赠送在商品域是 `buyAndSendGoods`(需先选好友),这里先做购买主链路。
final class GoodsDetailViewController: BaseViewController {

    private let item: GoodsItem
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let imageView = UIImageView()
    private let nameLabel = UILabel()
    private let durationLabel = UILabel()
    private let priceControl = UISegmentedControl()
    private let buyButton = WithdrawUI.primaryButton(title: "立即购买")

    private var options: [GoodsPriceOption] = []
    private var selectedIndex = 0
    private var isSubmitting = false

    var onPurchased: (() -> Void)?

    init(item: GoodsItem) {
        self.item = item
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "商品详情"
        setupUI()
        render()
    }

    private func setupUI() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 14
        contentStack.alignment = .fill
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20)
        ])

        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = Theme.Color.surface
        imageView.layer.cornerRadius = Theme.Metric.cornerLarge
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.heightAnchor.constraint(equalToConstant: 220).isActive = true
        imageView.setImage(url: item.image.flatMap(URL.init(string:)))
        contentStack.addArrangedSubview(imageView)

        nameLabel.font = Theme.Font.headline
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.numberOfLines = 0
        nameLabel.text = item.name
        contentStack.addArrangedSubview(nameLabel)

        durationLabel.font = Theme.Font.footnote
        durationLabel.textColor = Theme.Color.textSecondary
        durationLabel.text = "有效期：\(item.durationText)"
        contentStack.addArrangedSubview(durationLabel)

        let priceTitle = WithdrawUI.sectionTitle("选择价格档位")
        contentStack.addArrangedSubview(priceTitle)

        priceControl.selectedSegmentTintColor = Theme.Color.brand
        priceControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        priceControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        priceControl.addTarget(self, action: #selector(priceChanged), for: .valueChanged)
        priceControl.heightAnchor.constraint(equalToConstant: 36).isActive = true
        contentStack.addArrangedSubview(priceControl)

        let hint = UILabel()
        hint.font = Theme.Font.caption
        hint.textColor = Theme.Color.textTertiary
        hint.numberOfLines = 0
        hint.text = "购买成功后商品进入背包/装扮中心。iOS 上本页只消耗账户内已有余额，不提供外部支付入口。"
        contentStack.addArrangedSubview(hint)

        buyButton.addTarget(self, action: #selector(buyTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(buyButton)
    }

    private func render() {
        options = item.priceList
        if options.isEmpty {
            // 后端某些商品没有 priceList,只剩 price;此时无法构造 priceId,
            // 按后端 buyGoods(goodsId, priceId) 的签名不能乱传,直接禁用并提示。
            priceControl.removeAllSegments()
            priceControl.insertSegment(withTitle: item.priceText, at: 0, animated: false)
            priceControl.selectedSegmentIndex = 0
            priceControl.isEnabled = false
            buyButton.isEnabled = false
            buyButton.alpha = 0.4
            let alert = UILabel()
            alert.font = Theme.Font.caption
            alert.textColor = Theme.Color.brand
            alert.numberOfLines = 0
            alert.text = "该商品缺少价格档位(priceId)，暂时无法购买。"
            contentStack.addArrangedSubview(alert)
            return
        }

        priceControl.removeAllSegments()
        for (index, option) in options.enumerated() {
            priceControl.insertSegment(withTitle: "\(option.title) \(option.priceText)",
                                       at: index, animated: false)
        }
        selectedIndex = min(selectedIndex, options.count - 1)
        priceControl.selectedSegmentIndex = selectedIndex
        buyButton.isEnabled = !isSubmitting
        buyButton.alpha = isSubmitting ? 0.4 : 1
    }

    @objc private func priceChanged() {
        guard options.indices.contains(priceControl.selectedSegmentIndex) else { return }
        selectedIndex = priceControl.selectedSegmentIndex
    }

    @objc private func buyTapped() {
        guard !isSubmitting, options.indices.contains(selectedIndex) else { return }
        let option = options[selectedIndex]
        let alert = UIAlertController(
            title: "确认购买",
            message: "\(item.name) · \(option.title) · \(option.priceText)",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "购买", style: .default) { [weak self] _ in
            self?.buy(priceId: option.id)
        })
        present(alert, animated: true)
    }

    private func buy(priceId: String) {
        guard !priceId.isEmpty else {
            showToast("价格档位无效")
            return
        }
        isSubmitting = true
        render()
        showLoading("购买中")

        Task {
            do {
                try await GoodsShopService.buy(goodsId: item.id, priceId: priceId)
                await MainActor.run {
                    self.isSubmitting = false
                    self.hideLoading()
                    self.showToast("购买成功")
                    self.onPurchased?()
                    if let nav = self.navigationController {
                        nav.popViewController(animated: true)
                    } else {
                        self.dismiss(animated: true)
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
