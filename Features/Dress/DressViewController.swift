import UIKit

/// 装扮中心。
///
/// 四个品类(装扮 / 座驾 / 铭牌 / 主页),网格展示已拥有的物品,点击穿戴或脱下。
///
/// 与 Android `DressHomeActivity` + `DressListActivity` + `DressEquityFragment` 的差异:
/// Android 把「橱窗」和「我的」拆成两个 Activity、三个 Fragment;
/// 这里合到一个页面,用品类分段切换 —— 对用户来说这就是一件事。
final class DressViewController: BaseViewController {

    // 注意:存储属性的初始化器里不能用 `Self`(协变类型),必须写具体类型名。
    // 编译报错:covariant 'Self' type cannot be referenced from a stored property initializer
    private let segmented = UISegmentedControl(items: DressViewController.kinds.map(\.title))
    private let collectionView: UICollectionView
    private let emptyLabel = UILabel()

    private static let kinds: [DressItem.Kind] = [.dress, .mount, .nameplate, .homepage]

    private var currentKind: DressItem.Kind = .dress
    private var cache: [DressItem.Kind: [DressItem]] = [:]
    private var busyItemId: String?

    init() {
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 12
        layout.minimumInteritemSpacing = 0
        layout.sectionInset = UIEdgeInsets(top: 12, left: 16, bottom: 16, right: 16)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "装扮中心"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "商城", style: .plain, target: self, action: #selector(shopTapped)
        )
        setupUI()
        Task { await load(kind: currentKind) }
    }

    private func setupUI() {
        segmented.selectedSegmentIndex = 0
        segmented.selectedSegmentTintColor = Theme.Color.brand
        segmented.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        segmented.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        segmented.addTarget(self, action: #selector(kindChanged), for: .valueChanged)
        segmented.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmented)

        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(DressCell.self, forCellWithReuseIdentifier: DressCell.reuseID)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        emptyLabel.text = "还没有可用的装扮"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            segmented.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            segmented.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            segmented.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            segmented.heightAnchor.constraint(equalToConstant: 32),

            collectionView.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 4),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - 数据

    @objc private func shopTapped() {
        navigationController?.pushViewController(GoodsShopViewController(), animated: true)
    }

    @objc private func kindChanged() {
        let index = segmented.selectedSegmentIndex
        guard Self.kinds.indices.contains(index) else { return }
        currentKind = Self.kinds[index]

        collectionView.reloadData()
        updateEmptyState()

        if cache[currentKind] == nil {
            Task { await load(kind: currentKind) }
        }
    }

    private func load(kind: DressItem.Kind) async {
        do {
            let items = try await DressService.fetchMine(type: kind)
            await MainActor.run {
                cache[kind] = items
                if kind == currentKind {
                    collectionView.reloadData()
                    updateEmptyState()
                }
            }
        } catch {
            await MainActor.run {
                if kind == currentKind {
                    emptyLabel.text = (error as? LocalizedError)?.errorDescription ?? "加载失败"
                    emptyLabel.isHidden = false
                }
            }
        }
    }

    private func updateEmptyState() {
        let count = cache[currentKind]?.count ?? 0
        emptyLabel.text = "还没有可用的装扮"
        emptyLabel.isHidden = count > 0
    }

    private func items() -> [DressItem] {
        cache[currentKind] ?? []
    }

    // MARK: - 穿戴

    private func toggle(_ item: DressItem) {
        guard busyItemId == nil else { return }

        guard item.canWear() else {
            // canWear 已经把「没拥有 / 不可穿戴 / 已过期」都判过了
            if item.isExpired() {
                showToast("该装扮已过期")
            } else {
                showToast("该装扮不可穿戴")
            }
            return
        }

        busyItemId = item.id
        Task {
            do {
                if item.isWearing {
                    // 脱下按品类:`unWearGoods(type)`
                    try await DressService.unwear(type: currentKind)
                } else {
                    // 穿戴用背包记录 ID:`wearGoods(knapsackId, ...)`
                    try await DressService.wear(itemId: item.knapsackId)
                }
                // 同品类穿戴互斥:服务端会把旧的自动脱下,这里重新拉一次保证状态一致
                let refreshed = try? await DressService.fetchMine(type: currentKind)

                await MainActor.run {
                    busyItemId = nil
                    if let refreshed {
                        cache[currentKind] = refreshed
                    }
                    collectionView.reloadData()
                    showToast(item.isWearing ? "已脱下" : "已穿戴")
                }
            } catch {
                await MainActor.run {
                    busyItemId = nil
                    showError(error)
                }
            }
        }
    }
}

// MARK: - 网格

extension DressViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        items().count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: DressCell.reuseID,
                                                      for: indexPath)
        guard let cell = cell as? DressCell, items().indices.contains(indexPath.row) else { return cell }
        cell.configure(with: items()[indexPath.row])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let width = (collectionView.bounds.width - 32 - 12 * 2) / 3
        return CGSize(width: max(80, width), height: 128)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard items().indices.contains(indexPath.row) else { return }
        toggle(items()[indexPath.row])
    }
}

// MARK: - 单元格

private final class DressCell: UICollectionViewCell {

    static let reuseID = "DressCell"

    private let imageView = UIImageView()
    private let nameLabel = UILabel()
    private let stateLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)

        contentView.layer.cornerRadius = Theme.Metric.cornerMedium
        contentView.layer.borderWidth = 1
        contentView.layer.borderColor = UIColor.clear.cgColor

        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(imageView)

        nameLabel.font = Theme.Font.caption
        nameLabel.textColor = Theme.Color.textSecondary
        nameLabel.textAlignment = .center
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        stateLabel.font = UIFont.systemFont(ofSize: 10, weight: .medium)
        stateLabel.textAlignment = .center
        stateLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stateLabel)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            imageView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 56),
            imageView.heightAnchor.constraint(equalToConstant: 56),

            nameLabel.topAnchor.constraint(equalTo: imageView.bottomAnchor, constant: 8),
            nameLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 4),
            nameLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4),

            stateLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),
            stateLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with item: DressItem) {
        nameLabel.text = item.name
        imageView.setImage(url: item.image.flatMap(URL.init(string:)))

        let expired = item.isExpired()

        if expired {
            stateLabel.text = "已过期"
            stateLabel.textColor = Theme.Color.textTertiary
            contentView.backgroundColor = Theme.Color.surface
            contentView.layer.borderColor = UIColor.clear.cgColor
            imageView.alpha = 0.4
        } else if item.isWearing {
            stateLabel.text = "使用中"
            stateLabel.textColor = Theme.Color.brand
            contentView.backgroundColor = Theme.Color.brand.withAlphaComponent(0.12)
            contentView.layer.borderColor = Theme.Color.brand.cgColor
            imageView.alpha = 1
        } else {
            stateLabel.text = item.expireText()
            stateLabel.textColor = Theme.Color.textTertiary
            contentView.backgroundColor = Theme.Color.surface
            contentView.layer.borderColor = UIColor.clear.cgColor
            imageView.alpha = 1
        }
    }
}
