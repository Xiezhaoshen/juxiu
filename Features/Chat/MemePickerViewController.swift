import UIKit

/// 表情包选择面板(`meme/meme/list`)。发送时以图片消息发出。
final class MemePickerViewController: UIViewController {

    var onSelect: ((MemeItem) -> Void)?

    private let collectionView: UICollectionView
    private let emptyLabel = UILabel()
    private var items: [MemeItem] = []
    private var isLoading = false

    init() {
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 72, height: 72)
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 8
        layout.sectionInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        self.collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "管理",
            style: .plain,
            target: self,
            action: #selector(manageTapped)
        )
        view.backgroundColor = Theme.Color.surface
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(MemeCell.self, forCellWithReuseIdentifier: MemeCell.reuseID)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        emptyLabel.text = "还没有表情包"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])

        load()
    }

    @objc private func manageTapped() {
        let manage = MemeManageViewController()
        manage.onChanged = { [weak self] in
            self?.load()
        }
        navigationController?.pushViewController(manage, animated: true)
    }

    private func load() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            do {
                let items = try await MemeService.fetch()
                await MainActor.run {
                    self.isLoading = false
                    self.items = items
                    self.collectionView.reloadData()
                    self.emptyLabel.isHidden = !items.isEmpty
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.emptyLabel.text = "加载表情失败"
                    self.emptyLabel.isHidden = false
                }
            }
        }
    }
}

extension MemePickerViewController: UICollectionViewDataSource, UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        items.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: MemeCell.reuseID,
                                                     for: indexPath)
        if let cell = cell as? MemeCell, items.indices.contains(indexPath.item) {
            cell.configure(items[indexPath.item])
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard items.indices.contains(indexPath.item) else { return }
        onSelect?(items[indexPath.item])
    }
}

private final class MemeCell: UICollectionViewCell {

    static let reuseID = "MemeCell"

    private let imageView = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = Theme.Color.surfaceElevated
        imageView.layer.cornerRadius = 10
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(imageView)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            imageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(_ item: MemeItem) {
        imageView.setImage(url: item.imageURL)
    }
}
