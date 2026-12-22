import UIKit

/// 商品中心(装扮商城)。对应安卓 `DressHomeActivity` / `DressCenterActivity`。
/// 分类来自 `goods/goods/goodsHome`;点分类进入 `GoodsListViewController`。
final class GoodsShopViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var categories: [GoodsCategory] = []
    private var isLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "装扮商城"
        setupUI()
        load()
    }

    private func setupUI() {
        scrollView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 14
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    @objc private func pullToRefresh() {
        load()
    }

    private func load() {
        guard !isLoading else {
            refreshControl.endRefreshing()
            return
        }
        isLoading = true

        Task {
            do {
                let categories = try await GoodsShopService.fetchHome()
                await MainActor.run {
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.categories = categories
                    self.render()
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.showError(error)
                    self.render()
                }
            }
        }
    }

    private func render() {
        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        emptyLabel.isHidden = !categories.isEmpty

        for category in categories {
            let card = makeCategoryCard(category)
            contentStack.addArrangedSubview(card)
        }
    }

    private func makeCategoryCard(_ category: GoodsCategory) -> UIView {
        let card = UIButton(type: .custom)
        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerLarge
        card.contentHorizontalAlignment = .fill
        card.contentVerticalAlignment = .fill
        card.heightAnchor.constraint(equalToConstant: 108).isActive = true
        card.addTarget(self, action: #selector(categoryTapped(_:)), for: .touchUpInside)
        card.tag = categories.firstIndex(where: { $0.typeName == category.typeName
            && $0.type == category.type && $0.dressType == category.dressType }) ?? -1

        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = Theme.Metric.cornerMedium
        imageView.backgroundColor = Theme.Color.surfaceElevated
        imageView.translatesAutoresizingMaskIntoConstraints = false
        if let image = category.typeImage, let url = URL(string: image) {
            imageView.setImage(url: url)
        } else if let first = category.goods.first, let image = first.image, let url = URL(string: image) {
            imageView.setImage(url: url)
        }
        card.addSubview(imageView)

        let titleLabel = UILabel()
        titleLabel.text = category.typeName
        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(titleLabel)

        let subtitleLabel = UILabel()
        subtitleLabel.text = "\(category.goods.count) 件商品"
        subtitleLabel.font = Theme.Font.caption
        subtitleLabel.textColor = Theme.Color.textTertiary
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(subtitleLabel)

        let arrow = UIImageView(image: UIImage(systemName: "chevron.right"))
        arrow.tintColor = Theme.Color.textTertiary
        arrow.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(arrow)

        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            imageView.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 72),
            imageView.heightAnchor.constraint(equalToConstant: 72),

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 24),
            titleLabel.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: arrow.leadingAnchor, constant: -8),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: arrow.leadingAnchor, constant: -8),

            arrow.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            arrow.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            arrow.widthAnchor.constraint(equalToConstant: 10),
            arrow.heightAnchor.constraint(equalToConstant: 16)
        ])
        return card
    }

    @objc private func categoryTapped(_ sender: UIButton) {
        guard categories.indices.contains(sender.tag) else { return }
        let category = categories[sender.tag]
        let controller = GoodsListViewController(category: category)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }
}
