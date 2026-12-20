import UIKit

/// 礼物面板(底部弹层)。
///
/// 与 Android `GiftPop` 的对应关系:
/// - 顶部 Tab → `goods/goodsTab/tabList`
/// - 礼物网格 → `goods/goods/giftList?tabId=`
/// - 数量选择(1/10/66/188)→ **一次性请求发送 N 个**,不是发 N 次
/// - 发送 → `goods/goods/giveGift`
///
/// 特意没有做「点击礼物立即发送」:Android 也让用户先选数量。
/// 秀场类产品里这个交互直接关系到资损,不能为了手感省掉确认步骤。
final class GiftPanelView: UIView {

    private let dimView = UIView()
    private let panel = UIView()
    private let tabScrollView = UIScrollView()
    private let tabStack = UIStackView()
    private let collectionView: UICollectionView
    private let countButtons = UIStackView()
    private let sendButton = UIButton(type: .system)
    private let balanceLabel = UILabel()
    private let closeButton = UIButton(type: .system)

    private var tabs: [GiftTab] = []
    private var gifts: [GiftItem] = []
    private var selectedTabIndex = 0
    private var selectedGiftIndex = 0
    private var selectedCount = 1

    private let countOptions = [1, 10, 66, 188]

    /// 发送回调:(礼物, 数量)
    var onSend: ((GiftItem, Int) -> Void)?

    init() {
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 8
        layout.minimumInteritemSpacing = 0
        layout.scrollDirection = .vertical
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 构建

    private func setup() {
        backgroundColor = .clear

        dimView.backgroundColor = Theme.Color.scrim(0.4)
        dimView.alpha = 0
        dimView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dimView)
        dimView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(dismiss)))
        dimView.isUserInteractionEnabled = true

        panel.backgroundColor = Theme.Color.surface
        panel.layer.cornerRadius = 16
        panel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        panel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(panel)

        // Tab 栏
        tabScrollView.showsHorizontalScrollIndicator = false
        tabScrollView.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(tabScrollView)

        tabStack.axis = .horizontal
        tabStack.spacing = 8
        tabStack.translatesAutoresizingMaskIntoConstraints = false
        tabScrollView.addSubview(tabStack)

        closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        closeButton.tintColor = Theme.Color.textSecondary
        closeButton.addTarget(self, action: #selector(dismiss), for: .touchUpInside)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(closeButton)

        balanceLabel.font = Theme.Font.caption
        balanceLabel.textColor = Theme.Color.gold
        balanceLabel.text = "余额 —"
        balanceLabel.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(balanceLabel)

        // 礼物网格
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(GiftCell.self, forCellWithReuseIdentifier: GiftCell.reuseID)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(collectionView)

        // 数量 + 发送
        countButtons.axis = .horizontal
        countButtons.spacing = 8
        countButtons.distribution = .fillEqually
        countButtons.translatesAutoresizingMaskIntoConstraints = false
        for (index, value) in countOptions.enumerated() {
            let button = UIButton(type: .system)
            button.setTitle("\(value)", for: .normal)
            button.titleLabel?.font = Theme.Font.footnote
            button.tag = index
            button.layer.cornerRadius = 14
            button.addTarget(self, action: #selector(countTapped(_:)), for: .touchUpInside)
            countButtons.addArrangedSubview(button)
        }
        panel.addSubview(countButtons)

        sendButton.setTitle("发送", for: .normal)
        sendButton.titleLabel?.font = Theme.Font.bodyMedium
        sendButton.setTitleColor(.white, for: .normal)
        sendButton.backgroundColor = Theme.Color.brand
        sendButton.layer.cornerRadius = 20
        sendButton.addTarget(self, action: #selector(sendTapped), for: .touchUpInside)
        sendButton.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(sendButton)

        NSLayoutConstraint.activate([
            dimView.topAnchor.constraint(equalTo: topAnchor),
            dimView.leadingAnchor.constraint(equalTo: leadingAnchor),
            dimView.trailingAnchor.constraint(equalTo: trailingAnchor),
            dimView.bottomAnchor.constraint(equalTo: bottomAnchor),

            panel.leadingAnchor.constraint(equalTo: leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor),
            panel.heightAnchor.constraint(equalToConstant: 380),

            tabScrollView.topAnchor.constraint(equalTo: panel.topAnchor, constant: 12),
            tabScrollView.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            tabScrollView.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -8),
            tabScrollView.heightAnchor.constraint(equalToConstant: 32),

            tabStack.topAnchor.constraint(equalTo: tabScrollView.topAnchor),
            tabStack.bottomAnchor.constraint(equalTo: tabScrollView.bottomAnchor),
            tabStack.leadingAnchor.constraint(equalTo: tabScrollView.leadingAnchor),
            tabStack.trailingAnchor.constraint(equalTo: tabScrollView.trailingAnchor),
            tabStack.heightAnchor.constraint(equalTo: tabScrollView.heightAnchor),

            closeButton.topAnchor.constraint(equalTo: panel.topAnchor, constant: 12),
            closeButton.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),

            balanceLabel.topAnchor.constraint(equalTo: tabScrollView.bottomAnchor, constant: 8),
            balanceLabel.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),

            collectionView.topAnchor.constraint(equalTo: balanceLabel.bottomAnchor, constant: 8),
            collectionView.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 12),
            collectionView.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -12),
            collectionView.bottomAnchor.constraint(equalTo: countButtons.topAnchor, constant: -8),

            countButtons.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            countButtons.widthAnchor.constraint(equalToConstant: 180),
            countButtons.heightAnchor.constraint(equalToConstant: 28),
            countButtons.bottomAnchor.constraint(equalTo: panel.safeAreaLayoutGuide.bottomAnchor, constant: -12),

            sendButton.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
            sendButton.centerYAnchor.constraint(equalTo: countButtons.centerYAnchor),
            sendButton.widthAnchor.constraint(equalToConstant: 88),
            sendButton.heightAnchor.constraint(equalToConstant: 40)
        ])

        refreshCountButtons()
    }

    // MARK: - 展示

    func present(in host: UIView) {
        frame = host.bounds
        host.addSubview(self)

        panel.transform = CGAffineTransform(translationX: 0, y: 380)
        UIView.animate(withDuration: 0.24) {
            self.dimView.alpha = 1
            self.panel.transform = .identity
        }

        Task { await load() }
    }

    @objc func dismiss() {
        UIView.animate(withDuration: 0.2, animations: {
            self.dimView.alpha = 0
            self.panel.transform = CGAffineTransform(translationX: 0, y: 380)
        }, completion: { _ in
            self.removeFromSuperview()
        })
    }

    // MARK: - 数据

    private func load() async {
        do {
            // ⚠️ 后端**没有礼物分类接口**(`goods/goodsTab/tabList` 不存在,
            // 已用 Scripts/check_api_paths.py 核对)。所以这里只拉一份完整列表,
            // 不假装有 Tab。
            //
            // `giftList(giftType)` 的 giftType 语义未知,先不传,让服务端返回默认集合。
            let loadedGifts = try await GiftService.fetchGifts(giftType: nil)

            await MainActor.run {
                tabs = []
                gifts = loadedGifts
                selectedTabIndex = 0
                selectedGiftIndex = 0
                tabScrollView.isHidden = true
                rebuildTabs()
                collectionView.reloadData()
                updateBalance()
            }
        } catch {
            await MainActor.run {
                Log.error("礼物面板加载失败:\((error as? LocalizedError)?.errorDescription ?? "")")
            }
        }
    }

    private func updateBalance() {
        let coin = AuthManager.shared.currentUser?.integralNum ?? 0
        balanceLabel.text = "余额 \(Int(coin)) 金币"
    }

    private func rebuildTabs() {
        tabStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        for (index, tab) in tabs.enumerated() {
            let button = UIButton(type: .system)
            // contentEdgeInsets 在 iOS 15 起弃用,改用 UIButton.Configuration
            var config = UIButton.Configuration.plain()
            config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12)
            var title = AttributedString(tab.name)
            title.font = Theme.Font.footnote
            config.attributedTitle = title
            button.configuration = config
            button.tag = index
            button.layer.cornerRadius = 14
            button.addTarget(self, action: #selector(tabTapped(_:)), for: .touchUpInside)
            button.heightAnchor.constraint(equalToConstant: 28).isActive = true
            tabStack.addArrangedSubview(button)
        }

        refreshTabSelection()
    }

    private func refreshTabSelection() {
        for (index, view) in tabStack.arrangedSubviews.enumerated() {
            guard let button = view as? UIButton else { continue }
            let selected = index == selectedTabIndex
            button.backgroundColor = selected ? Theme.Color.brand : Theme.Color.surfaceElevated
            button.setTitleColor(selected ? .white : Theme.Color.textSecondary, for: .normal)
        }
    }

    private func refreshCountButtons() {
        for (index, view) in countButtons.arrangedSubviews.enumerated() {
            guard let button = view as? UIButton else { continue }
            let selected = countOptions[index] == selectedCount
            button.backgroundColor = selected
                ? Theme.Color.brand.withAlphaComponent(0.18)
                : Theme.Color.surfaceElevated
            button.setTitleColor(selected ? Theme.Color.brand : Theme.Color.textSecondary, for: .normal)
            button.layer.borderWidth = selected ? 1 : 0
            button.layer.borderColor = Theme.Color.brand.cgColor
        }
    }

    // MARK: - Actions

    @objc private func tabTapped(_ sender: UIButton) {
        guard sender.tag != selectedTabIndex, sender.tag < tabs.count else { return }
        selectedTabIndex = sender.tag
        refreshTabSelection()

        let tab = tabs[sender.tag]
        Task {
            let loaded = (try? await GiftService.fetchGifts(giftType: Int(tab.id))) ?? []
            await MainActor.run {
                gifts = loaded
                selectedGiftIndex = 0
                collectionView.reloadData()
            }
        }
    }

    @objc private func countTapped(_ sender: UIButton) {
        guard sender.tag < countOptions.count else { return }
        selectedCount = countOptions[sender.tag]
        refreshCountButtons()
    }

    @objc private func sendTapped() {
        guard selectedGiftIndex < gifts.count else { return }
        let gift = gifts[selectedGiftIndex]
        onSend?(gift, selectedCount)
        dismiss()
    }
}

// MARK: - 网格

extension GiftPanelView: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        gifts.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: GiftCell.reuseID,
                                                      for: indexPath)
        guard let cell = cell as? GiftCell else { return cell }
        cell.configure(with: gifts[indexPath.item], selected: indexPath.item == selectedGiftIndex)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let width = (collectionView.bounds.width) / 4.0
        return CGSize(width: width, height: 96)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        selectedGiftIndex = indexPath.item
        collectionView.reloadData()
    }
}

// MARK: - 单元格

private final class GiftCell: UICollectionViewCell {

    static let reuseID = "GiftCell"

    private let iconView = UIImageView()
    private let nameLabel = UILabel()
    private let priceLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)

        contentView.layer.cornerRadius = Theme.Metric.cornerSmall
        contentView.layer.borderWidth = 1
        contentView.layer.borderColor = UIColor.clear.cgColor

        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false

        nameLabel.font = Theme.Font.caption
        nameLabel.textColor = Theme.Color.textSecondary
        nameLabel.textAlignment = .center
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        priceLabel.font = Theme.Font.caption
        priceLabel.textColor = Theme.Color.gold
        priceLabel.textAlignment = .center
        priceLabel.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(iconView)
        contentView.addSubview(nameLabel)
        contentView.addSubview(priceLabel)

        NSLayoutConstraint.activate([
            iconView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            iconView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 44),
            iconView.heightAnchor.constraint(equalToConstant: 44),

            nameLabel.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 4),
            nameLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 2),
            nameLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -2),

            priceLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),
            priceLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with gift: GiftItem, selected: Bool) {
        nameLabel.text = gift.name
        priceLabel.text = gift.isFromBag ? "背包" : gift.priceText
        iconView.setImage(url: gift.iconURL.flatMap(URL.init(string:)))

        contentView.backgroundColor = selected
            ? Theme.Color.brand.withAlphaComponent(0.14)
            : .clear
        contentView.layer.borderColor = selected
            ? Theme.Color.brand.cgColor
            : UIColor.clear.cgColor
    }
}
