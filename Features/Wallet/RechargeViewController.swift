import UIKit
import StoreKit

/// 充值页。
///
/// 两条硬规则(违反会被 App Store 拒):
/// 1. 只能用 IAP,不得出现任何第三方支付入口
/// 2. **价格必须取自 StoreKit**(`Product.displayPrice`),不能用后端下发的金额自己拼
///    —— 否则会被判定为「价格展示与实际扣款不一致」
@available(iOS 15.0, *)
final class RechargeViewController: BaseViewController {

    private let collectionView: UICollectionView
    private var products: [RechargeProduct] = []
    private var storeProducts: [String: Product] = [:]
    private var isPurchasing = false

    init() {
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 12
        layout.minimumInteritemSpacing = 12
        layout.sectionInset = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "充值金币"
        setupUI()
        Task { await load() }
    }

    private func setupUI() {
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(RechargeCell.self, forCellWithReuseIdentifier: RechargeCell.reuseID)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "恢复购买", style: .plain, target: self, action: #selector(restoreTapped)
        )
    }

    // MARK: - 数据

    private func load() async {
        showLoading("加载商品")

        do {
            let payload = try await APIClient.shared.request(
                Endpoint(
                    path: API.Recharge.menu, method: .get,
                    parameters: Endpoint.params(("type", 1), ("isPutaway", 1)),
                    requiresAuth: false
                ),
                as: RechargeMenuPayload.self
            )

            let items = payload.products
            guard !items.isEmpty else {
                await MainActor.run {
                    hideLoading()
                    showToast("后端未返回充值档位")
                }
                return
            }

            // 只保留配置了 IAP 商品 ID 的档位;其余在 iOS 上不可购买
            let ids = items.compactMap { $0.productId }.filter { !$0.isEmpty }
            let fetched = (try? await IAPManager.shared.loadProducts(productIds: ids)) ?? []
            var map: [String: Product] = [:]
            for product in fetched { map[product.id] = product }

            await MainActor.run {
                hideLoading()
                products = items.filter { ($0.productId?.isEmpty == false) }
                storeProducts = map

                if products.isEmpty {
                    showToast("后端档位缺少 productId,无法内购")
                } else if map.isEmpty {
                    showToast("App Store 未返回商品,请检查商品是否已创建并待审核")
                }
                collectionView.reloadData()
            }
        } catch {
            await MainActor.run {
                hideLoading()
                showError(error)
            }
        }
    }

    // MARK: - 购买

    private func purchase(at index: Int) {
        guard !isPurchasing else { return }
        guard index < products.count else { return }

        let product = products[index]
        guard let productId = product.productId else { return }

        isPurchasing = true
        showLoading("购买中")

        Task {
            do {
                _ = try await PaymentService.shared.purchaseAndVerify(productId: productId, type: .coin)
                await MainActor.run {
                    isPurchasing = false
                    hideLoading()
                    showSuccessAlert()
                }
            } catch let error as IAPManager.IAPError {
                await MainActor.run {
                    isPurchasing = false
                    hideLoading()
                    if case .userCancelled = error { return }
                    showToast(error.localizedDescription)
                }
            } catch {
                await MainActor.run {
                    isPurchasing = false
                    hideLoading()
                    showError(error)
                }
            }
        }
    }

    private func showSuccessAlert() {
        let alert = UIAlertController(title: "充值成功", message: "金币将在稍后到账", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好的", style: .default))
        present(alert, animated: true)
    }

    @objc private func restoreTapped() {
        showLoading("恢复中")
        Task {
            let count = await PaymentService.shared.restoreAndReplay()
            await MainActor.run {
                hideLoading()
                showToast(count > 0 ? "已恢复 \(count) 笔购买" : "没有可恢复的购买")
            }
        }
    }
}

// MARK: - 商品卡片

@available(iOS 15.0, *)
private final class RechargeCell: UICollectionViewCell {

    static let reuseID = "RechargeCell"

    private let coinLabel = UILabel()
    private let priceLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)

        contentView.backgroundColor = Theme.Color.surface
        contentView.layer.cornerRadius = Theme.Metric.cornerMedium
        contentView.layer.borderWidth = 1
        contentView.layer.borderColor = Theme.Color.separator.cgColor

        coinLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        coinLabel.textColor = Theme.Color.gold
        coinLabel.textAlignment = .center
        coinLabel.translatesAutoresizingMaskIntoConstraints = false

        priceLabel.font = Theme.Font.footnote
        priceLabel.textColor = Theme.Color.textSecondary
        priceLabel.textAlignment = .center
        priceLabel.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(coinLabel)
        contentView.addSubview(priceLabel)

        NSLayoutConstraint.activate([
            coinLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            coinLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor, constant: -10),
            priceLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            priceLabel.topAnchor.constraint(equalTo: coinLabel.bottomAnchor, constant: 6)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(coinText: String, priceText: String) {
        coinLabel.text = coinText
        priceLabel.text = priceText
    }
}

// MARK: - 数据源

@available(iOS 15.0, *)
extension RechargeViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        products.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: RechargeCell.reuseID,
                                                      for: indexPath)
        guard let cell = cell as? RechargeCell else { return cell }

        let item = products[indexPath.item]
        // 价格一律优先取 StoreKit 的本地化价格
        let priceText = item.productId
            .flatMap { storeProducts[$0]?.displayPrice }
            ?? item.displayPrice

        cell.configure(coinText: item.coinText, priceText: priceText)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let width = (collectionView.bounds.width - 16 * 2 - 12 * 2) / 3
        return CGSize(width: max(80, width), height: 88)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        purchase(at: indexPath.item)
    }
}
