import UIKit

/// 直播间心愿单。对应安卓 `WishPop`(主播端)/ `UserWishPop`(用户端):
/// 列表来自 `direct/directSeeding/directGoodsWishList`;
/// 主播可增删,观众可把礼物送给主播(走现有 `GiftService.send`)。
final class WishlistViewController: BaseViewController {

    private let roomId: String
    private let anchorUserId: String
    private let isAnchor: Bool

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()
    private let totalLabel = UILabel()

    private var items: [WishItem] = []
    private var isLoading = false
    private var busyWishId: String?

    init(roomId: String, anchorUserId: String, isAnchor: Bool) {
        self.roomId = roomId
        self.anchorUserId = anchorUserId
        self.isAnchor = isAnchor
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "心愿单"
        navigationItem.rightBarButtonItem = isAnchor
            ? UIBarButtonItem(barButtonSystemItem: .add,
                              target: self,
                              action: #selector(addTapped))
            : nil
        setupUI()
        load()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        sethideBottomBar()
    }

    private func sethideBottomBar() {
        navigationController?.setNavigationBarHidden(false, animated: false)
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 112
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(WishlistCell.self, forCellReuseIdentifier: WishlistCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        totalLabel.font = Theme.Font.footnote
        totalLabel.textColor = Theme.Color.androidAccent
        totalLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(totalLabel)

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.text = isAnchor ? "还没有心愿单\n点右上角「+」添加心愿礼物" : "主播还没有设置心愿单"
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            totalLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            totalLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            totalLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 16),

            tableView.topAnchor.constraint(equalTo: totalLabel.bottomAnchor, constant: 4),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        load()
    }

    private func load() {
        guard AuthManager.shared.isLoggedIn else {
            refreshControl.endRefreshing()
            return
        }
        guard !isLoading else {
            refreshControl.endRefreshing()
            return
        }
        isLoading = true
        Task {
            do {
                let items = try await WishlistService.fetch(roomId: roomId)
                await MainActor.run {
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.items = items
                    self.apply(items)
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

    private func apply(_ items: [WishItem]) {
        tableView.reloadData()
        if items.isEmpty {
            totalLabel.text = ""
            emptyLabel.isHidden = false
        } else {
            let total = items.reduce(0) { $0 + $1.totalValue }
            totalLabel.text = "总价值 \(String(format: "%.0f", total)) 星币"
            emptyLabel.isHidden = true
        }
    }

    // MARK: - 主播添加/删除

    @objc private func addTapped() {
        guard isAnchor else {
            showToast("只有主播可以管理心愿单")
            return
        }
        let picker = WishAddViewController(roomId: roomId)
        picker.onAdded = { [weak self] in
            self?.load()
        }
        let nav = UINavigationController(rootViewController: picker)
        present(nav, animated: true)
    }

    private func delete(_ item: WishItem) {
        guard busyWishId == nil else { return }
        let alert = UIAlertController(title: "删除心愿单",
                                      message: "确定删除 \(item.name) 的心愿吗？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.busyWishId = item.id
            Task {
                do {
                    try await WishlistService.delete(roomId: self.roomId, wishId: item.id)
                    await MainActor.run {
                        self.busyWishId = nil
                        self.showToast("已删除")
                        self.load()
                    }
                } catch {
                    await MainActor.run {
                        self.busyWishId = nil
                        self.showError(error)
                    }
                }
            }
        })
        present(alert, animated: true)
    }

    // MARK: - 观众送礼

    private func sendGift(for item: WishItem) {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        guard !item.isCompleted else {
            showToast("该心愿已完成")
            return
        }
        guard item.remaining > 0, !item.goodsId.isEmpty else {
            showToast("心愿信息不完整")
            return
        }
        guard !anchorUserId.isEmpty else {
            showToast("缺少主播信息")
            return
        }

        let count = item.remaining
        let gift = GiftItem(JSONObject([
            "id": item.goodsId,
            "name": item.name,
            "price": item.price,
            "image": item.image ?? ""
        ]))

        let alert = UIAlertController(
            title: "送满心愿",
            message: "送出 \(count) 个 \(item.name)，价值 \(String(format: "%.0f", item.price * Double(count))) 星币",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: .default) { [weak self] _ in
            guard let self, self.busyWishId == nil else { return }
            self.busyWishId = item.id
            Task {
                do {
                    _ = try await GiftService.send(gift: gift,
                                                   recipientId: self.anchorUserId,
                                                   count: count,
                                                   roomId: self.roomId)
                    await MainActor.run {
                        self.busyWishId = nil
                        self.showToast("已送出，心愿进度已更新")
                        self.load()
                    }
                } catch {
                    await MainActor.run {
                        self.busyWishId = nil
                        self.showError(error)
                    }
                }
            }
        })
        present(alert, animated: true)
    }
}

extension WishlistViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: WishlistCell.reuseID,
                                                for: indexPath)
        guard let cell = cell as? WishlistCell, items.indices.contains(indexPath.row) else {
            return cell
        }
        let item = items[indexPath.row]
        cell.configure(with: item, isAnchor: isAnchor)
        cell.onAction = { [weak self] in
            if self?.isAnchor == true {
                self?.delete(item)
            } else {
                self?.sendGift(for: item)
            }
        }
        return cell
    }
}

private final class WishlistCell: UITableViewCell {

    static let reuseID = "WishlistCell"

    var onAction: (() -> Void)?

    private let imageView = UIImageView()
    private let nameLabel = UILabel()
    private let priceLabel = UILabel()
    private let progressLabel = UILabel()
    private let progressTrack = UIProgressView(progressViewStyle: .default)
    private let actionButton = UIButton(type: .system)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        let card = UIView()
        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerMedium
        card.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(card)

        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = Theme.Color.surfaceElevated
        imageView.layer.cornerRadius = Theme.Metric.cornerSmall
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(imageView)

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(nameLabel)

        priceLabel.font = Theme.Font.footnote
        priceLabel.textColor = Theme.Color.gold
        priceLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(priceLabel)

        progressLabel.font = Theme.Font.caption
        progressLabel.textColor = Theme.Color.textTertiary
        progressLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(progressLabel)

        progressTrack.progressTintColor = Theme.Color.androidAccent
        progressTrack.trackTintColor = Theme.Color.separator
        progressTrack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(progressTrack)

        actionButton.titleLabel?.font = Theme.Font.caption
        actionButton.layer.cornerRadius = 14
        actionButton.clipsToBounds = true
        actionButton.addTarget(self, action: #selector(actionTapped), for: .touchUpInside)
        actionButton.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(actionButton)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),

            imageView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            imageView.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 64),
            imageView.heightAnchor.constraint(equalToConstant: 64),

            nameLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            nameLabel.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 10),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: actionButton.leadingAnchor, constant: -8),

            priceLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            priceLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),

            progressLabel.topAnchor.constraint(equalTo: priceLabel.bottomAnchor, constant: 3),
            progressLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),

            progressTrack.topAnchor.constraint(equalTo: progressLabel.bottomAnchor, constant: 5),
            progressTrack.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            progressTrack.trailingAnchor.constraint(equalTo: actionButton.leadingAnchor, constant: -8),

            actionButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            actionButton.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            actionButton.widthAnchor.constraint(equalToConstant: 64),
            actionButton.heightAnchor.constraint(equalToConstant: 28)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with item: WishItem, isAnchor: Bool) {
        imageView.setImage(url: item.image.flatMap(URL.init(string:)))
        nameLabel.text = item.name
        priceLabel.text = item.priceText
        progressLabel.text = item.progressText
        progressTrack.progress = Float(item.progress)

        actionButton.setTitle(isAnchor ? "删除" : (item.isCompleted ? "已完成" : "送满心愿"), for: .normal)
        actionButton.isEnabled = isAnchor || !item.isCompleted
        if isAnchor {
            actionButton.backgroundColor = Theme.Color.surfaceElevated
            actionButton.setTitleColor(Theme.Color.brand, for: .normal)
        } else {
            actionButton.backgroundColor = item.isCompleted ? Theme.Color.separator : Theme.Color.brand
            actionButton.setTitleColor(item.isCompleted ? Theme.Color.textTertiary : .white, for: .normal)
        }
    }

    @objc private func actionTapped() {
        onAction?()
    }
}
