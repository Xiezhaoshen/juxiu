import UIKit

/// 标签选择页。
///
/// 对应 Android `user-lib/activity/CharacterLabelActivity`:
/// - type == 1 性格标签(`user/queryCharacterTag`)
/// - type == 2 兴趣标签(`user/queryInterestTag` → 保存 `interestTag`)
/// - type == 3 喜欢的声音(`user/queryFavoriteSoundTag`)
///
/// **后端差异(已核对 Java Controller)**:
/// - `queryCharacterTag` / `queryFavoriteSoundTag` 在后端不存在;
///   且 `UserDTO` 里也没有 `characterTag` / `favoriteSoundTag` 字段,
///   所以这两个入口只展示明确的「暂未开放」占位,不发任何请求。
/// - 兴趣标签后端实际接口是 `interest/interestTags/interestList`(GET),
///   保存字段是 `UserDTO.interestTagIds`,不是 Android 旧代码里的 `interestTag`。
final class CharacterLabelViewController: BaseViewController {

    private let kind: ProfileEditTagKind
    private var selectedIds: Set<String>
    private let onSaved: (([String]) -> Void)?

    private var options: [ProfileEditTagOption] = []
    private var isLoading = false

    private let counterLabel = UILabel()
    private let collectionView: UICollectionView
    private let emptyLabel = UILabel()
    private let blockedView = UIView()

    init(kind: ProfileEditTagKind,
         selectedIds: [String],
         onSaved: (([String]) -> Void)? = nil) {
        self.kind = kind
        self.selectedIds = Set(selectedIds)
        self.onSaved = onSaved

        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 10
        layout.sectionInset = UIEdgeInsets(top: 12, left: 16, bottom: 16, right: 16)
        self.collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = kind.title
        setupUI()

        if kind == .interest {
            navigationItem.rightBarButtonItem = UIBarButtonItem(
                title: "保存",
                style: .plain,
                target: self,
                action: #selector(saveTapped)
            )
            Task { await load() }
        } else {
            collectionView.isHidden = true
            emptyLabel.isHidden = true
            blockedView.isHidden = false
            counterLabel.isHidden = true
        }
    }

    private func setupUI() {
        counterLabel.font = Theme.Font.footnote
        counterLabel.textColor = Theme.Color.textTertiary
        counterLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(counterLabel)

        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(ProfileEditTagCell.self,
                                forCellWithReuseIdentifier: ProfileEditTagCell.reuseID)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        emptyLabel.text = "暂无可选标签"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        buildBlockedView()
        blockedView.isHidden = true
        view.addSubview(blockedView)

        NSLayoutConstraint.activate([
            counterLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            counterLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            counterLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),

            collectionView.topAnchor.constraint(equalTo: counterLabel.bottomAnchor, constant: 4),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),

            blockedView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            blockedView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            blockedView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            blockedView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])

        updateCounter()
    }

    private func buildBlockedView() {
        let icon = UIImageView(image: UIImage(systemName: "exclamationmark.triangle"))
        icon.tintColor = Theme.Color.textTertiary
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = UILabel()
        titleLabel.text = "该标签功能暂未开放"
        titleLabel.font = Theme.Font.headline
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let detailLabel = UILabel()
        detailLabel.text = "后端还没有提供查询与保存该标签的接口。\n可以先去编辑兴趣标签。"
        detailLabel.font = Theme.Font.footnote
        detailLabel.textColor = Theme.Color.textTertiary
        detailLabel.textAlignment = .center
        detailLabel.numberOfLines = 0
        detailLabel.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView(arrangedSubviews: [icon, titleLabel, detailLabel])
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        blockedView.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: blockedView.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: blockedView.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: blockedView.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: blockedView.trailingAnchor, constant: -32),

            icon.widthAnchor.constraint(equalToConstant: 40),
            icon.heightAnchor.constraint(equalToConstant: 40)
        ])
    }

    // MARK: - 数据

    private func load() async {
        isLoading = true
        do {
            let items = try await ProfileEditService.fetchInterestTags()
            await MainActor.run {
                self.isLoading = false
                self.options = items
                // 只保留后端当前仍然存在的 id,避免脏数据带进保存。
                let valid = Set(items.map(\.id))
                self.selectedIds = self.selectedIds.intersection(valid)
                self.collectionView.reloadData()
                self.emptyLabel.isHidden = !items.isEmpty
                self.updateCounter()
            }
        } catch {
            await MainActor.run {
                self.isLoading = false
                self.emptyLabel.isHidden = false
                self.showError(error)
            }
        }
    }

    private func updateCounter() {
        guard kind == .interest else { return }
        counterLabel.text = "\(kind.counterPrefix)(\(selectedIds.count)/3)"
    }

    private func orderedSelectedIds() -> [String] {
        options.map(\.id).filter { selectedIds.contains($0) }
    }

    @objc private func saveTapped() {
        let ids = orderedSelectedIds()
        guard !ids.isEmpty else {
            showToast("请选择兴趣标签")
            return
        }
        guard !isLoading else { return }

        showLoading("保存中")
        Task {
            do {
                try await ProfileEditService.saveInterestTagIds(ids)
                await MainActor.run {
                    self.hideLoading()
                    self.onSaved?(ids)
                    self.showToast("修改成功")
                    if let navigationController, navigationController.viewControllers.count > 1 {
                        navigationController.popViewController(animated: true)
                    } else {
                        self.dismiss(animated: true)
                    }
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

extension CharacterLabelViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        options.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: ProfileEditTagCell.reuseID,
            for: indexPath
        )
        if let cell = cell as? ProfileEditTagCell {
            let option = options[indexPath.item]
            cell.configure(option: option, isSelected: selectedIds.contains(option.id))
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let option = options[indexPath.item]
        let font = Theme.Font.footnote
        let textWidth = (option.displayName as NSString).size(withAttributes: [.font: font]).width
        let available = collectionView.bounds.width - 32
        let width = min(max(64, ceil(textWidth) + 36), max(64, available))
        return CGSize(width: width, height: 34)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard options.indices.contains(indexPath.item) else { return }
        let id = options[indexPath.item].id

        if selectedIds.contains(id) {
            selectedIds.remove(id)
        } else {
            if selectedIds.count >= 3 {
                showToast("最多选择三个")
                return
            }
            selectedIds.insert(id)
        }

        collectionView.reloadItems(at: [indexPath])
        updateCounter()
    }
}

// MARK: - 标签单元格

final class ProfileEditTagCell: UICollectionViewCell {

    static let reuseID = "ProfileEditTagCell"

    private let titleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.cornerRadius = 17
        contentView.layer.borderWidth = 1
        contentView.clipsToBounds = true

        titleLabel.font = Theme.Font.footnote
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        NSLayoutConstraint.activate([
            titleLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: contentView.leadingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -10)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(option: ProfileEditTagOption, isSelected: Bool) {
        titleLabel.text = option.displayName
        if isSelected {
            contentView.backgroundColor = Theme.Color.brand
            contentView.layer.borderColor = Theme.Color.brand.cgColor
            titleLabel.textColor = .white
        } else {
            contentView.backgroundColor = Theme.Color.surface
            contentView.layer.borderColor = Theme.Color.separator.cgColor
            titleLabel.textColor = Theme.Color.textSecondary
        }
    }
}
