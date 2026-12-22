import UIKit

/// 商品分类列表。对应安卓 `DressListActivity`:
/// 网格展示 `goods/goods/goodsList`,点商品弹出购买面板。
final class GoodsListViewController: BaseViewController {

    private let category: GoodsCategory
    private let gridLayout = UICollectionViewFlowLayout()
    private var collectionView: UICollectionView!
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var items: [GoodsItem] = []
    private var page = 1
    private let pageSize = 10
    private var hasMore = false
    private var isLoading = false
    private var requestId = 0

    init(category: GoodsCategory) {
        self.category = category
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = category.typeName
        setupUI()
        load(reset: true)
    }

    private func setupUI() {
        gridLayout.minimumLineSpacing = 12
        gridLayout.minimumInteritemSpacing = 10
        gridLayout.sectionInset = UIEdgeInsets(top: 12, left: 16, bottom: 24, right: 16)

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: gridLayout)
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(GoodsCell.self, forCellWithReuseIdentifier: GoodsCell.reuseID)
        collectionView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])

        if !category.goods.isEmpty {
            items = category.goods
            collectionView.reloadData()
        }
    }

    @objc private func pullToRefresh() {
        load(reset: true)
    }

    private func load(reset: Bool) {
        if !reset, (isLoading || !hasMore) { return }
        if reset {
            requestId += 1
            page = 1
            hasMore = false
            // 保留 goodsHome 带来的首屏商品,直到新数据返回。
        }
        let currentId = requestId
        let targetPage = reset ? 1 : page + 1
        isLoading = true
        updateEmptyState()

        Task {
            do {
                let result = try await GoodsShopService.fetchList(type: category.type,
                                                                 dressType: category.dressType,
                                                                 page: targetPage,
                                                                 pageSize: pageSize)
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    if reset {
                        self.items = result.items
                        self.page = 1
                    } else {
                        self.items.append(contentsOf: result.items)
                        self.page = targetPage
                    }
                    self.hasMore = result.items.count >= self.pageSize
                    self.collectionView.reloadData()
                    self.updateEmptyState()
                }
            } catch {
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.updateEmptyState()
                    if self.items.isEmpty { self.showError(error) }
                }
            }
        }
    }

    private func updateEmptyState() {
        if items.isEmpty {
            emptyLabel.text = isLoading ? "加载中…" : "该分类暂无可售商品"
            emptyLabel.isHidden = false
        } else {
            emptyLabel.isHidden = true
        }
    }

    private func presentDetail(for item: GoodsItem) {
        guard !item.id.isEmpty else { return }
        let controller = GoodsDetailViewController(item: item)
        controller.onPurchased = { [weak self] in
            // 购买成功后刷新列表(已拥有状态可能变化)。
            self?.load(reset: true)
        }
        if let sheet = controller.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
        }
        present(controller, animated: true)
    }
}

extension GoodsListViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        items.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: GoodsCell.reuseID,
                                                    for: indexPath)
        if let cell = cell as? GoodsCell, items.indices.contains(indexPath.item) {
            cell.configure(with: items[indexPath.item])
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard items.indices.contains(indexPath.item) else { return }
        presentDetail(for: items[indexPath.item])
    }

    func collectionView(_ collectionView: UICollectionView,
                        willDisplay cell: UICollectionViewCell,
                        forItemAt indexPath: IndexPath) {
        guard hasMore, !isLoading, indexPath.item >= items.count - 4 else { return }
        load(reset: false)
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let spacing: CGFloat = 10
        let width = floor((collectionView.bounds.width - 32 - spacing * 2) / 3)
        return CGSize(width: max(width, 1), height: 148)
    }
}

private final class GoodsCell: UICollectionViewCell {

    static let reuseID = "GoodsCell"

    private let imageView = UIImageView()
    private let nameLabel = UILabel()
    private let priceLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = Theme.Color.surface
        contentView.layer.cornerRadius = Theme.Metric.cornerMedium
        contentView.clipsToBounds = true

        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.backgroundColor = Theme.Color.surfaceElevated
        imageView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(imageView)

        nameLabel.font = Theme.Font.caption
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.textAlignment = .center
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        priceLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        priceLabel.textColor = Theme.Color.gold
        priceLabel.textAlignment = .center
        priceLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(priceLabel)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            imageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            imageView.heightAnchor.constraint(equalToConstant: 96),

            nameLabel.topAnchor.constraint(equalTo: imageView.bottomAnchor, constant: 6),
            nameLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 4),
            nameLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4),

            priceLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),
            priceLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with item: GoodsItem) {
        nameLabel.text = item.name
        priceLabel.text = item.priceText
        imageView.setImage(url: item.image.flatMap(URL.init(string:)))
    }
}
