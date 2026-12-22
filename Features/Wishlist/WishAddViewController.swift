import UIKit

/// 添加心愿单礼物。对应安卓 `AddWishPop`:
/// 选礼物 + 数量(快捷 10 / 50 / 100 或自定义 1~10000)。
final class WishAddViewController: BaseViewController {

    private let roomId: String
    var onAdded: (() -> Void)?

    private let gridLayout = UICollectionViewFlowLayout()
    private var collectionView: UICollectionView!
    private let countField = UITextField()
    private let submitButton = WithdrawUI.primaryButton(title: "添加心愿")
    private let emptyLabel = UILabel()
    private var countButtons: [UIButton] = []

    private var gifts: [GiftItem] = []
    private var selectedGift: GiftItem?
    private var selectedCount: Int?
    private var isSubmitting = false

    init(roomId: String) {
        self.roomId = roomId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "添加心愿"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "取消", style: .plain, target: self, action: #selector(cancelTapped)
        )
        setupUI()
        loadGifts()
    }

    private func setupUI() {
        let hint = WithdrawUI.sectionTitle("选择礼物")
        hint.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hint)

        gridLayout.minimumLineSpacing = 10
        gridLayout.minimumInteritemSpacing = 8
        gridLayout.sectionInset = .zero
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: gridLayout)
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(WishGiftCell.self, forCellWithReuseIdentifier: WishGiftCell.reuseID)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.text = "礼物列表加载中…"
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        let countTitle = WithdrawUI.sectionTitle("心愿数量（1~10000）")
        countTitle.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(countTitle)

        let countRow = UIStackView()
        countRow.axis = .horizontal
        countRow.spacing = 8
        countRow.translatesAutoresizingMaskIntoConstraints = false
        for value in WishlistValidator.presets {
            let button = UIButton(type: .system)
            button.setTitle("\(value)", for: .normal)
            button.tag = value
            button.titleLabel?.font = Theme.Font.footnote
            button.setTitleColor(Theme.Color.textPrimary, for: .normal)
            button.backgroundColor = Theme.Color.surface
            button.layer.cornerRadius = 16
            button.heightAnchor.constraint(equalToConstant: 32).isActive = true
            button.addTarget(self, action: #selector(presetTapped(_:)), for: .touchUpInside)
            countButtons.append(button)
            countRow.addArrangedSubview(button)
        }
        view.addSubview(countRow)

        countField.keyboardType = .numberPad
        countField.font = Theme.Font.body
        countField.textColor = Theme.Color.textPrimary
        countField.backgroundColor = Theme.Color.surface
        countField.layer.cornerRadius = Theme.Metric.cornerMedium
        countField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        countField.leftViewMode = .always
        countField.attributedPlaceholder = NSAttributedString(
            string: "自定义数量（留空则用上方档位）",
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
        countField.inputAccessoryView = WithdrawUI.numericKeyboardToolbar(
            target: self, action: #selector(dismissKeyboard)
        )
        countField.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(countField)

        submitButton.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)
        submitButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(submitButton)

        NSLayoutConstraint.activate([
            hint.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            hint.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),

            collectionView.topAnchor.constraint(equalTo: hint.bottomAnchor, constant: 8),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            collectionView.heightAnchor.constraint(equalToConstant: 220),

            emptyLabel.centerXAnchor.constraint(equalTo: collectionView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: collectionView.centerYAnchor),

            countTitle.topAnchor.constraint(equalTo: collectionView.bottomAnchor, constant: 12),
            countTitle.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),

            countRow.topAnchor.constraint(equalTo: countTitle.bottomAnchor, constant: 8),
            countRow.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            countRow.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            countField.topAnchor.constraint(equalTo: countRow.bottomAnchor, constant: 10),
            countField.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            countField.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            countField.heightAnchor.constraint(equalToConstant: 48),

            submitButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            submitButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            submitButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12)
        ])
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    private func loadGifts() {
        guard !isSubmitting else { return }
        Task {
            do {
                let gifts = try await GiftService.fetchGifts()
                await MainActor.run {
                    self.gifts = gifts
                    self.emptyLabel.isHidden = !gifts.isEmpty
                    self.emptyLabel.text = "礼物列表为空"
                    self.collectionView.reloadData()
                }
            } catch {
                await MainActor.run {
                    self.emptyLabel.text = "礼物列表加载失败"
                    self.showError(error)
                }
            }
        }
    }

    @objc private func presetTapped(_ sender: UIButton) {
        selectedCount = sender.tag
        countField.text = "\(sender.tag)"
        updateCountButtons()
    }

    private func updateCountButtons() {
        for button in countButtons {
            let selected = selectedCount == button.tag
            button.backgroundColor = selected ? Theme.Color.androidAccent : Theme.Color.surface
            button.setTitleColor(selected ? UIColor(hex: 0x0A1F15) : Theme.Color.textPrimary, for: .normal)
        }
    }

    @objc private func submitTapped() {
        view.endEditing(true)
        guard !isSubmitting else { return }
        guard let gift = selectedGift else {
            showToast("请选择心愿礼物")
            return
        }

        let text = (countField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let count: Int
        if !text.isEmpty {
            guard let value = WishlistValidator.validateCount(text) else {
                showToast("请输入正确的心愿数量")
                return
            }
            count = value
        } else if let selectedCount {
            count = selectedCount
        } else {
            showToast("请选择或输入心愿数量")
            return
        }
        if let error = WishlistValidator.validate(count: count) {
            showToast(error.localizedDescription)
            return
        }

        isSubmitting = true
        submitButton.isEnabled = false
        submitButton.alpha = 0.4
        showLoading("添加中")

        Task {
            do {
                try await WishlistService.add(roomId: roomId,
                                              goodsId: gift.id,
                                              count: count)
                await MainActor.run {
                    self.isSubmitting = false
                    self.hideLoading()
                    self.onAdded?()
                    self.dismiss(animated: true)
                }
            } catch {
                await MainActor.run {
                    self.isSubmitting = false
                    self.submitButton.isEnabled = true
                    self.submitButton.alpha = 1
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }
}

extension WishAddViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        gifts.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: WishGiftCell.reuseID,
                                                    for: indexPath)
        if let cell = cell as? WishGiftCell, gifts.indices.contains(indexPath.item) {
            cell.configure(with: gifts[indexPath.item],
                           selected: selectedGift?.id == gifts[indexPath.item].id)
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard gifts.indices.contains(indexPath.item) else { return }
        selectedGift = gifts[indexPath.item]
        collectionView.reloadData()
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let spacing: CGFloat = 8
        let width = floor((collectionView.bounds.width - spacing * 3) / 4)
        return CGSize(width: max(width, 1), height: 100)
    }
}

private final class WishGiftCell: UICollectionViewCell {

    static let reuseID = "WishGiftCell"

    private let imageView = UIImageView()
    private let nameLabel = UILabel()
    private let priceLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.cornerRadius = Theme.Metric.cornerMedium
        contentView.layer.borderWidth = 1
        contentView.backgroundColor = Theme.Color.surface

        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(imageView)

        nameLabel.font = Theme.Font.caption
        nameLabel.textColor = Theme.Color.textSecondary
        nameLabel.textAlignment = .center
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        priceLabel.font = Theme.Font.caption
        priceLabel.textColor = Theme.Color.gold
        priceLabel.textAlignment = .center
        priceLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(priceLabel)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            imageView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 48),
            imageView.heightAnchor.constraint(equalToConstant: 48),

            nameLabel.topAnchor.constraint(equalTo: imageView.bottomAnchor, constant: 4),
            nameLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 4),
            nameLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4),

            priceLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),
            priceLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with gift: GiftItem, selected: Bool) {
        nameLabel.text = gift.name
        priceLabel.text = gift.priceText
        imageView.setImage(url: gift.iconURL.flatMap(URL.init(string:)))
        contentView.layer.borderColor = (selected
            ? Theme.Color.androidAccent
            : Theme.Color.separator).cgColor
        contentView.backgroundColor = selected
            ? Theme.Color.androidAccent.withAlphaComponent(0.12)
            : Theme.Color.surface
    }
}
