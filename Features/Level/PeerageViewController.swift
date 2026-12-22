import UIKit

/// 爵位。
///
/// 展示「我的爵位」+ 可购买档位,购买走 IAP(`type = 3`,`peerageId` + `monthNum`)。
///
/// 一个必须守住的边界:**后端没给 IAP 商品 ID 时不允许发起购买**。
/// App Store 3.1.1 要求数字商品必须走内购,所以这里既不能用金币直接扣
/// (那是 Android 的路径),也不能给一个点了没反应的按钮 ——
/// 后者会让用户以为功能坏了。
final class PeerageViewController: BaseViewController {

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let mineCard = UIView()
    private let mineLabel = UILabel()
    private let emptyLabel = UILabel()

    private var mine: Peerage?
    private var peerages: [Peerage] = []
    private var isPurchasing = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "爵位"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "设置称号", style: .plain, target: self, action: #selector(kingNameTapped)
        )
        setupUI()
        Task { await load() }
    }

    @objc private func kingNameTapped() {
        navigationController?.pushViewController(KingNameViewController(), animated: true)
    }

    private func setupUI() {
        buildMineCard()

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 92
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(PeerageCell.self, forCellReuseIdentifier: PeerageCell.reuseID)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        tableView.tableHeaderView = mineCard

        emptyLabel.text = "暂无可购买的爵位"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private func buildMineCard() {
        mineCard.backgroundColor = Theme.Color.surface
        mineCard.layer.cornerRadius = Theme.Metric.cornerLarge
        mineCard.clipsToBounds = true

        mineLabel.font = Theme.Font.bodyMedium
        mineLabel.textColor = Theme.Color.gold
        mineLabel.numberOfLines = 0
        mineLabel.translatesAutoresizingMaskIntoConstraints = false
        mineCard.addSubview(mineLabel)

        NSLayoutConstraint.activate([
            mineLabel.topAnchor.constraint(equalTo: mineCard.topAnchor, constant: 18),
            mineLabel.leadingAnchor.constraint(equalTo: mineCard.leadingAnchor, constant: 20),
            mineLabel.trailingAnchor.constraint(equalTo: mineCard.trailingAnchor, constant: -20),
            mineLabel.bottomAnchor.constraint(equalTo: mineCard.bottomAnchor, constant: -18)
        ])

        let width = UIScreen.main.bounds.width - 32
        mineCard.frame = CGRect(x: 0, y: 0, width: width, height: 64)
    }

    // MARK: - 数据

    private func load() async {
        do {
            let result = try await PeerageService.fetch()
            await MainActor.run {
                mine = result.mine
                peerages = result.list
                render()
            }
        } catch {
            await MainActor.run {
                emptyLabel.isHidden = false
                emptyLabel.text = (error as? LocalizedError)?.errorDescription ?? "加载失败"
            }
        }
    }

    private func render() {
        if let mine {
            mineLabel.text = "我的爵位:\(mine.name)"
        } else {
            mineLabel.text = "尚未开通爵位"
        }
        tableView.reloadData()
        emptyLabel.isHidden = !peerages.isEmpty
    }

    // MARK: - 购买

    private func purchase(_ peerage: Peerage) {
        guard !isPurchasing else { return }
        guard #available(iOS 15.0, *) else {
            showToast("当前系统版本不支持内购")
            return
        }

        guard let productId = peerage.iapProductId else {
            // 后端还没提供爵位商品 ID —— 明确告知,而不是假装可以买
            showToast("爵位内购尚未配置,请联系运营")
            return
        }

        let months = peerage.monthOptions
        let picker = UIAlertController(title: "选择时长", message: peerage.priceText, preferredStyle: .actionSheet)
        for month in months {
            picker.addAction(UIAlertAction(title: "\(month) 个月", style: .default) { [weak self] _ in
                self?.performPurchase(peerage, productId: productId, months: month)
            })
        }
        picker.addAction(UIAlertAction(title: "取消", style: .cancel))
        // iPad 需要 popover 锚点,否则会崩
        picker.popoverPresentationController?.sourceView = view
        picker.popoverPresentationController?.sourceRect = CGRect(
            x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1
        )
        present(picker, animated: true)
    }

    @available(iOS 15.0, *)
    private func performPurchase(_ peerage: Peerage, productId: String, months: Int) {
        isPurchasing = true
        showLoading("购买中")

        Task {
            do {
                _ = try await PaymentService.shared.purchaseAndVerify(
                    productId: productId,
                    type: .peerage,
                    peerageId: peerage.id,
                    monthNum: months
                )
                await MainActor.run {
                    isPurchasing = false
                    hideLoading()
                    showToast("爵位已开通")
                    Task { await load() }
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
}

// MARK: - 列表

extension PeerageViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        peerages.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: PeerageCell.reuseID, for: indexPath)
        if let cell = cell as? PeerageCell, peerages.indices.contains(indexPath.row) {
            cell.configure(with: peerages[indexPath.row], isMine: peerages[indexPath.row].id == mine?.id)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard peerages.indices.contains(indexPath.row) else { return }
        purchase(peerages[indexPath.row])
    }
}

// MARK: - 单元格

private final class PeerageCell: UITableViewCell {

    static let reuseID = "PeerageCell"

    private let iconView = UIImageView()
    private let nameLabel = UILabel()
    private let rightsLabel = UILabel()
    private let priceLabel = UILabel()
    private let ownedLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = .clear
        selectionStyle = .none
        contentView.backgroundColor = Theme.Color.surface
        contentView.layer.cornerRadius = Theme.Metric.cornerLarge

        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(iconView)

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.gold
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        rightsLabel.font = Theme.Font.caption
        rightsLabel.textColor = Theme.Color.textTertiary
        rightsLabel.numberOfLines = 2
        rightsLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(rightsLabel)

        priceLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        priceLabel.textColor = Theme.Color.textPrimary
        priceLabel.textAlignment = .right
        priceLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(priceLabel)

        ownedLabel.text = "已拥有"
        ownedLabel.font = Theme.Font.caption
        ownedLabel.textColor = Theme.Color.success
        ownedLabel.isHidden = true
        ownedLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(ownedLabel)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            iconView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 44),
            iconView.heightAnchor.constraint(equalToConstant: 44),

            nameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            nameLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: priceLabel.leadingAnchor, constant: -8),

            rightsLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            rightsLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            rightsLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),

            priceLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
            priceLabel.centerYAnchor.constraint(equalTo: nameLabel.centerYAnchor),

            ownedLabel.trailingAnchor.constraint(equalTo: priceLabel.trailingAnchor),
            ownedLabel.topAnchor.constraint(equalTo: priceLabel.bottomAnchor, constant: 2)
        ])

        contentView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12).isActive = true
        contentView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12).isActive = true
        contentView.topAnchor.constraint(equalTo: topAnchor, constant: 5).isActive = true
        contentView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5).isActive = true
    }

    func configure(with peerage: Peerage, isMine: Bool) {
        nameLabel.text = peerage.name
        rightsLabel.text = peerage.rights.isEmpty
            ? "暂无权益说明"
            : peerage.rights.prefix(3).joined(separator: " · ")
        priceLabel.text = peerage.priceText
        iconView.setImage(url: peerage.icon.flatMap(URL.init(string:)))
        ownedLabel.isHidden = !isMine
    }
}
