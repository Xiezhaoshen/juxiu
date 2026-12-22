import UIKit

/// 用户相册。
///
/// 对应 Android:
/// - `user-lib/fragment/PhotoAlbumFragment`(他人相册,4 列网格 + 大图)
/// - `user-lib/activity/UserDetailsActivity` 里本人相册的上传/删除
///
/// 接口:
/// - 列表 `user/userImage/imageListBy`(GET,`toUserId` + 分页)
/// - 添加 `user/userImage/add`(POST,`image`)
/// - 删除 `user/userImage/removeImage`(POST,`imageId`)
///
/// 服务端最多允许 9 张,添加前先在本地拦一次,避免白上传。
final class PhotoAlbumViewController: BaseViewController {

    private let initialUserId: String
    private let isEditable: Bool

    private var userId: String = ""
    private var images: [ProfileEditAlbumImage] = []
    private var isUploading = false

    private let collectionView: UICollectionView
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    init(userId: String = "", isEditable: Bool = false) {
        self.initialUserId = userId
        self.isEditable = isEditable

        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 4
        layout.minimumLineSpacing = 4
        layout.sectionInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        self.collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "相册"
        userId = initialUserId.isEmpty
            ? (AuthManager.shared.currentUser?.id ?? "")
            : initialUserId

        if isEditable {
            navigationItem.rightBarButtonItem = UIBarButtonItem(
                title: "添加",
                style: .plain,
                target: self,
                action: #selector(addTapped)
            )
        }
        setupUI()
        Task { await load() }
    }

    private func setupUI() {
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(ProfileEditPhotoCell.self,
                                forCellWithReuseIdentifier: ProfileEditPhotoCell.reuseID)
        collectionView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        emptyLabel.text = "还没有照片"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        Task { await load() }
    }

    private func load() async {
        guard !userId.isEmpty else {
            await MainActor.run {
                self.refreshControl.endRefreshing()
                self.images = []
                self.collectionView.reloadData()
                self.emptyLabel.isHidden = false
            }
            return
        }
        do {
            let items = try await ProfileEditService.fetchAlbum(userId: userId)
            await MainActor.run {
                self.images = items
                self.refreshControl.endRefreshing()
                self.collectionView.reloadData()
                self.emptyLabel.isHidden = !items.isEmpty
            }
        } catch {
            await MainActor.run {
                self.refreshControl.endRefreshing()
                self.collectionView.reloadData()
                self.emptyLabel.isHidden = !self.images.isEmpty
                self.showError(error)
            }
        }
    }

    // MARK: - 添加

    @objc private func addTapped() {
        guard !isUploading else { return }
        guard images.count < 9 else {
            showToast("最多可添加9张相册")
            return
        }
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.allowsEditing = true
        picker.delegate = self
        present(picker, animated: true)
    }

    private func uploadAndAdd(_ image: UIImage) {
        guard let data = image.jpegData(compressionQuality: 0.8) else {
            showToast("图片处理失败")
            return
        }
        isUploading = true
        showLoading("上传中")
        Task {
            do {
                let url = try await ProfileEditService.uploadImage(data)
                try await ProfileEditService.addAlbum(image: url)
                await MainActor.run {
                    self.hideLoading()
                    self.isUploading = false
                    self.showToast("添加成功")
                }
                await load()
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.isUploading = false
                    self.showError(error)
                }
            }
        }
    }

    // MARK: - 查看 / 删除

    private func openBrowser(at item: Int) {
        let urls = images.map(\.image).filter { !$0.isEmpty }
        guard !urls.isEmpty else { return }
        let browser = PhotoBrowserViewController(images: urls, startIndex: min(item, urls.count - 1))
        navigationController?.pushViewController(browser, animated: true)
    }

    private func confirmDelete(at item: Int) {
        guard images.indices.contains(item) else { return }
        let target = images[item]
        let alert = UIAlertController(title: "删除照片",
                                      message: "确认删除这张照片？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            self?.delete(target: target)
        })
        present(alert, animated: true)
    }

    private func delete(target: ProfileEditAlbumImage) {
        guard !target.id.isEmpty else {
            showToast("照片编号缺失，无法删除")
            return
        }
        showLoading("删除中")
        Task {
            do {
                try await ProfileEditService.removeAlbum(imageId: target.id)
                await MainActor.run {
                    self.hideLoading()
                    self.images.removeAll { $0.id == target.id }
                    self.collectionView.reloadData()
                    self.emptyLabel.isHidden = !self.images.isEmpty
                    self.showToast("删除成功")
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

// MARK: - 列表

extension PhotoAlbumViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        images.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: ProfileEditPhotoCell.reuseID,
            for: indexPath
        )
        if let cell = cell as? ProfileEditPhotoCell {
            cell.configure(imageURL: images[indexPath.item].image)
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let horizontalInset: CGFloat = 12 * 2
        let spacing: CGFloat = 4 * 3
        let available = view.bounds.width - horizontalInset - spacing
        let side = max(40, floor(available / 4))
        return CGSize(width: side, height: side)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        if isEditable {
            let alert = UIAlertController(title: "相册照片", message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "查看大图", style: .default) { [weak self] _ in
                self?.openBrowser(at: indexPath.item)
            })
            alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
                self?.confirmDelete(at: indexPath.item)
            })
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            present(alert, animated: true)
        } else {
            openBrowser(at: indexPath.item)
        }
    }
}

// MARK: - 选图

extension PhotoAlbumViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {

    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true)
        let image = (info[.editedImage] as? UIImage) ?? (info[.originalImage] as? UIImage)
        guard let image else { return }
        uploadAndAdd(image)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }
}

// MARK: - 单元格

/// 相册网格单元格。资料页 / 他人主页复用。
final class ProfileEditPhotoCell: UICollectionViewCell {

    static let reuseID = "ProfileEditPhotoCell"

    private let imageView = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = Theme.Color.surfaceElevated
        contentView.layer.cornerRadius = 4
        contentView.clipsToBounds = true

        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.backgroundColor = Theme.Color.surfaceElevated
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

    override func prepareForReuse() {
        super.prepareForReuse()
        imageView.image = nil
    }

    func configure(imageURL: String) {
        imageView.setImage(url: URL(string: imageURL))
    }
}
