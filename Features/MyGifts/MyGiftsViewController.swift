import UIKit

/// 我的礼物。
///
/// Android `MyGiftActivity` 的「我收到的礼物 / 我赠送的礼物」两个 Tab 中,
/// 后端只实现了「收到的礼物」;同时 `UserGiftFragment` 又把收到的礼物分成
/// 已点亮 / 未点亮。这里按后端真实能力实现已点亮 / 未点亮两个列表,
/// 并补上 `getLightenNum` 的数量角标。
final class MyGiftsViewController: BaseViewController {

    /// 为空表示当前登录用户;否则查看指定用户的礼物墙。
    private let targetUserId: String

    private let captionLabel = UILabel()
    private let kindControl = UISegmentedControl(items: MyGiftKind.allCases.map { $0.title })
    private let giftTableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var kind: MyGiftKind = .lit
    private var items: [MyGiftItem] = []
    private let pageSize = 30
    private var page = 1
    private var hasMore = false
    private var isLoading = false
    private var requestId = 0

    init(userId: String = "") {
        self.targetUserId = userId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var resolvedUserId: String {
        targetUserId.isEmpty ? (TokenStore.shared.userId ?? "") : targetUserId
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = targetUserId.isEmpty ? "我的礼物" : "TA 的礼物"
        setupUI()
        loadCounts()
        load(reset: true)
    }

    private func setupUI() {
        captionLabel.font = Theme.Font.footnote
        captionLabel.textColor = Theme.Color.textSecondary
        captionLabel.text = "收到的礼物"
        captionLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(captionLabel)

        kindControl.selectedSegmentIndex = 0
        kindControl.selectedSegmentTintColor = Theme.Color.brand
        kindControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        kindControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        kindControl.addTarget(self, action: #selector(kindChanged), for: .valueChanged)
        kindControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(kindControl)

        giftTableView.backgroundColor = .clear
        giftTableView.separatorStyle = .none
        giftTableView.rowHeight = 84
        giftTableView.dataSource = self
        giftTableView.delegate = self
        giftTableView.register(MyGiftCell.self, forCellReuseIdentifier: MyGiftCell.reuseID)
        giftTableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        giftTableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(giftTableView)

        emptyLabel.text = MyGiftKind.lit.emptyText
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            captionLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            captionLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            captionLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            kindControl.topAnchor.constraint(equalTo: captionLabel.bottomAnchor, constant: 10),
            kindControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            kindControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            kindControl.heightAnchor.constraint(equalToConstant: 32),

            giftTableView.topAnchor.constraint(equalTo: kindControl.bottomAnchor, constant: 8),
            giftTableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            giftTableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            giftTableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    @objc private func kindChanged() {
        guard MyGiftKind.allCases.indices.contains(kindControl.selectedSegmentIndex) else { return }
        kind = MyGiftKind.allCases[kindControl.selectedSegmentIndex]
        items = []
        page = 1
        hasMore = false
        emptyLabel.text = kind.emptyText
        emptyLabel.isHidden = true
        giftTableView.reloadData()
        load(reset: true)
    }

    @objc private func pullToRefresh() {
        loadCounts()
        load(reset: true)
    }

    private func loadCounts() {
        let toUserId = resolvedUserId
        guard !toUserId.isEmpty else { return }
        Task {
            do {
                let counts = try await MyGiftsService.fetchLightenCounts(toUserId: toUserId)
                await MainActor.run {
                    self.kindControl.setTitle("已点亮(\(counts.litCount))", forSegmentAt: 0)
                    self.kindControl.setTitle("未点亮(\(counts.unlitCount))", forSegmentAt: 1)
                }
            } catch {
                // 数量角标只是增强展示,失败时保留「已点亮 / 未点亮」默认标题。
            }
        }
    }

    private func load(reset: Bool) {
        let toUserId = resolvedUserId
        guard AuthManager.shared.isLoggedIn, !toUserId.isEmpty else {
            refreshControl.endRefreshing()
            if items.isEmpty {
                emptyLabel.text = targetUserId.isEmpty ? "登录后查看我的礼物" : "登录后查看礼物"
                emptyLabel.isHidden = false
            }
            return
        }

        if !reset, (isLoading || !hasMore) { return }
        if reset {
            requestId += 1
            page = 1
            hasMore = false
        }
        let currentId = requestId
        let targetPage = reset ? 1 : page + 1
        let targetKind = kind
        let targetPageSize = pageSize
        isLoading = true

        Task {
            do {
                let result = try await MyGiftsService.fetch(
                    kind: targetKind,
                    toUserId: toUserId,
                    page: targetPage,
                    pageSize: targetPageSize
                )
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    if reset {
                        self.items = result
                        self.page = 1
                    } else {
                        self.items.append(contentsOf: result)
                        self.page = targetPage
                    }
                    self.hasMore = result.count >= self.pageSize
                    self.emptyLabel.text = targetKind.emptyText
                    self.emptyLabel.isHidden = !self.items.isEmpty
                    self.giftTableView.reloadData()
                }
            } catch {
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    if self.items.isEmpty {
                        self.emptyLabel.text = (error as? LocalizedError)?.errorDescription ?? "加载失败"
                        self.emptyLabel.isHidden = false
                    }
                    self.showError(error)
                }
            }
        }
    }
}

// MARK: - 列表

extension MyGiftsViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: MyGiftCell.reuseID, for: indexPath)
        guard let cell = cell as? MyGiftCell, items.indices.contains(indexPath.row) else {
            return cell
        }
        cell.configure(with: items[indexPath.row], isLit: kind == .lit)
        return cell
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        guard hasMore, !isLoading, indexPath.row >= items.count - 3 else { return }
        load(reset: false)
    }
}

// MARK: - 单元格

private final class MyGiftCell: UITableViewCell {

    static let reuseID = "MyGiftCell"

    private let giftImageView = UIImageView()
    private let nameLabel = UILabel()
    private let countLabel = UILabel()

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
        contentView.layer.cornerRadius = Theme.Metric.cornerMedium

        giftImageView.contentMode = .scaleAspectFill
        giftImageView.clipsToBounds = true
        giftImageView.layer.cornerRadius = 10
        giftImageView.backgroundColor = Theme.Color.surfaceElevated
        giftImageView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(giftImageView)

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        countLabel.font = Theme.Font.footnote
        countLabel.textColor = Theme.Color.textSecondary
        countLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(countLabel)

        NSLayoutConstraint.activate([
            giftImageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            giftImageView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            giftImageView.widthAnchor.constraint(equalToConstant: 54),
            giftImageView.heightAnchor.constraint(equalToConstant: 54),

            nameLabel.leadingAnchor.constraint(equalTo: giftImageView.trailingAnchor, constant: 12),
            nameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 18),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: countLabel.leadingAnchor, constant: -8),

            countLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
            countLabel.centerYAnchor.constraint(equalTo: nameLabel.centerYAnchor)
        ])

        contentView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12).isActive = true
        contentView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12).isActive = true
        contentView.topAnchor.constraint(equalTo: topAnchor, constant: 4).isActive = true
        contentView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4).isActive = true
    }

    func configure(with item: MyGiftItem, isLit: Bool) {
        giftImageView.setImage(url: item.image.flatMap(URL.init(string:)))
        giftImageView.alpha = isLit ? 1 : 0.35
        nameLabel.text = item.name
        countLabel.text = item.countText
    }
}
