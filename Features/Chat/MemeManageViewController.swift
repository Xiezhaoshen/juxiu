import UIKit
import PhotosUI

/// 自定义表情管理(安卓 `ChatImageEditActivity`):查看已收藏、添加、删除。
final class MemeManageViewController: BaseViewController {

    private let collectionView: UICollectionView
    private let emptyLabel = UILabel()
    private let refreshControl = UIRefreshControl()
    private var items: [MemeItem] = []
    private var isLoading = false

    var onChanged: (() -> Void)?

    init() {
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 84, height: 84)
        layout.minimumInteritemSpacing = 10
        layout.minimumLineSpacing = 10
        layout.sectionInset = UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        self.collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "表情管理"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "添加",
            style: .plain,
            target: self,
            action: #selector(addTapped)
        )
        setupUI()
        load()
    }

    private func setupUI() {
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.register(MemeManageCell.self, forCellWithReuseIdentifier: MemeManageCell.reuseID)
        collectionView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        emptyLabel.text = "还没有自定义表情，点右上角添加"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    @objc private func pullToRefresh() { load() }

    private func load() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            do {
                let items = try await MemeService.fetch(type: 2)
                await MainActor.run {
                    self.isLoading = false
                    self.items = items
                    self.refreshControl.endRefreshing()
                    self.collectionView.reloadData()
                    self.emptyLabel.isHidden = !items.isEmpty
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.showError(error)
                }
            }
        }
    }

    @objc private func addTapped() {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    private func promptName(for url: String) {
        let alert = UIAlertController(title: "添加表情", message: "给表情起个名字", preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "表情名称"
            field.text = "自定义表情"
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "添加", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let name = (alert?.textFields?.first?.text ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            self.add(name: name.isEmpty ? "自定义表情" : name, image: url)
        })
        present(alert, animated: true)
    }

    private func add(name: String, image: String) {
        showLoading("添加中")
        Task {
            do {
                try await MemeService.add(name: name, image: image)
                await MainActor.run {
                    self.hideLoading()
                    self.showToast("添加成功")
                    self.onChanged?()
                    self.load()
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func confirmDelete(_ item: MemeItem) {
        let alert = UIAlertController(title: "删除表情",
                                      message: "确定删除「\(item.name)」吗？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.showLoading("删除中")
            Task {
                do {
                    try await MemeService.delete(ids: [item.id])
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("删除成功")
                        self.onChanged?()
                        self.load()
                    }
                } catch {
                    await MainActor.run {
                        self.hideLoading()
                        self.showError(error)
                    }
                }
            }
        })
        present(alert, animated: true)
    }
}

extension MemeManageViewController: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        items.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: MemeManageCell.reuseID,
                                                     for: indexPath)
        if let cell = cell as? MemeManageCell, items.indices.contains(indexPath.item) {
            let item = items[indexPath.item]
            cell.configure(item)
            cell.onDelete = { [weak self] in self?.confirmDelete(item) }
        }
        return cell
    }
}

extension MemeManageViewController: PHPickerViewControllerDelegate {

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider,
              provider.canLoadObject(ofClass: UIImage.self) else { return }
        provider.loadObject(ofClass: UIImage.self) { [weak self] object, error in
            guard let self else { return }
            if let error {
                DispatchQueue.main.async { self.showToast("读取图片失败：\(error.localizedDescription)") }
                return
            }
            guard let image = object as? UIImage,
                  let data = image.jpegData(compressionQuality: 0.85) else {
                DispatchQueue.main.async { self.showToast("图片处理失败") }
                return
            }
            Task {
                do {
                    let url = try await Uploader.uploadImage(data, fileName: "meme.jpg")
                    await MainActor.run { self.promptName(for: url) }
                } catch {
                    await MainActor.run { self.showError(error) }
                }
            }
        }
    }
}

private final class MemeManageCell: UICollectionViewCell {

    static let reuseID = "MemeManageCell"

    private let imageView = UIImageView()
    private let deleteButton = UIButton(type: .system)
    private var item: MemeItem?

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = Theme.Color.surface
        contentView.layer.cornerRadius = 12

        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(imageView)

        deleteButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        deleteButton.tintColor = .white
        deleteButton.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        deleteButton.layer.cornerRadius = 12
        deleteButton.addTarget(self, action: #selector(deleteTapped), for: .touchUpInside)
        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(deleteButton)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            imageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 6),
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -6),
            imageView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),

            deleteButton.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            deleteButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4),
            deleteButton.widthAnchor.constraint(equalToConstant: 24),
            deleteButton.heightAnchor.constraint(equalToConstant: 24)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var onDelete: (() -> Void)?

    @objc private func deleteTapped() {
        onDelete?()
    }

    func configure(_ item: MemeItem) {
        self.item = item
        imageView.setImage(url: item.imageURL)
    }
}
