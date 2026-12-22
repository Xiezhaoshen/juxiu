import UIKit

/// 福利活动(安卓 `GiftEventActivity`)：头像框 / 铭牌两栏。
/// 接口 `goods/goodsWeal/goodsWealList?gainType=1/2`。
final class GiftEventViewController: BaseViewController {

    private let segmented = UISegmentedControl(items: ["头像框", "铭牌"])
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var gainType = 1
    private var items: [GiftWealItem] = []
    private var isLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "福利活动"
        setupUI()
        load()
    }

    private func setupUI() {
        segmented.selectedSegmentIndex = 0
        segmented.selectedSegmentTintColor = Theme.Color.brand
        segmented.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        segmented.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        segmented.addTarget(self, action: #selector(typeChanged), for: .valueChanged)
        segmented.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmented)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 78
        tableView.dataSource = self
        tableView.register(GiftWealCell.self, forCellReuseIdentifier: GiftWealCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "该栏目暂无活动"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center

        NSLayoutConstraint.activate([
            segmented.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            segmented.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            segmented.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            segmented.heightAnchor.constraint(equalToConstant: 32),

            tableView.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    @objc private func pullToRefresh() { load() }

    @objc private func typeChanged() {
        gainType = segmented.selectedSegmentIndex == 1 ? 2 : 1
        load()
    }

    private func load() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            do {
                let items = try await GiftActivityService.fetchWeal(gainType: gainType)
                await MainActor.run {
                    self.isLoading = false
                    self.items = items
                    self.refreshControl.endRefreshing()
                    self.tableView.reloadData()
                    self.tableView.backgroundView = items.isEmpty ? self.emptyLabel : nil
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
}

extension GiftEventViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: GiftWealCell.reuseID, for: indexPath)
        if let cell = cell as? GiftWealCell, items.indices.contains(indexPath.row) {
            cell.configure(items[indexPath.row])
        }
        return cell
    }
}

private final class GiftWealCell: UITableViewCell {

    static let reuseID = "GiftWealCell"

    private let goodsImage = UIImageView()
    private let gainImage = UIImageView()
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        for image in [goodsImage, gainImage] {
            image.contentMode = .scaleAspectFit
            image.clipsToBounds = true
            image.layer.cornerRadius = 8
            image.backgroundColor = Theme.Color.surfaceElevated
            image.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(image)
        }

        let arrow = UIImageView(image: UIImage(systemName: "arrow.right"))
        arrow.tintColor = Theme.Color.textTertiary
        arrow.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(arrow)

        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        detailLabel.font = Theme.Font.caption
        detailLabel.textColor = Theme.Color.textTertiary
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(detailLabel)

        NSLayoutConstraint.activate([
            goodsImage.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            goodsImage.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            goodsImage.widthAnchor.constraint(equalToConstant: 48),
            goodsImage.heightAnchor.constraint(equalToConstant: 48),

            arrow.leadingAnchor.constraint(equalTo: goodsImage.trailingAnchor, constant: 8),
            arrow.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            arrow.widthAnchor.constraint(equalToConstant: 16),

            gainImage.leadingAnchor.constraint(equalTo: arrow.trailingAnchor, constant: 8),
            gainImage.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            gainImage.widthAnchor.constraint(equalToConstant: 48),
            gainImage.heightAnchor.constraint(equalToConstant: 48),

            titleLabel.leadingAnchor.constraint(equalTo: gainImage.trailingAnchor, constant: 10),
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            detailLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            detailLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            detailLabel.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -16)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(_ item: GiftWealItem) {
        goodsImage.setImage(url: item.goodsImage.flatMap(URL.init(string:)))
        gainImage.setImage(url: item.gainGoodsImage.flatMap(URL.init(string:)))
        titleLabel.text = "\(item.goodsName) → \(item.gainGoodsName)"
        detailLabel.text = "\(item.integralNum) 金币 · \(item.gainDayNum) 天"
    }
}
