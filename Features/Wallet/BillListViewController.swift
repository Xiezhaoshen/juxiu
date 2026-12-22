import UIKit

/// 账单页。
///
/// 三个 Tab 对应三张不同的流水表,接口路径、字段语义都略有差异,
/// 但展示结构一致(日期分组 + 带方向的金额),所以复用一个列表。
final class BillListViewController: BaseViewController {

    private let segmented = UISegmentedControl(items: BillKind.allCases.map(\.title))
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let emptyLabel = UILabel()

    private var currentKind: BillKind = .integral
    private var sections: [BillSection] = []
    private var loadedKinds: Set<BillKind> = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "账单"
        setupUI()
        Task { await load(kind: .integral) }
    }

    private func setupUI() {
        segmented.selectedSegmentIndex = 0
        segmented.selectedSegmentTintColor = Theme.Color.brand
        segmented.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        segmented.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        segmented.addTarget(self, action: #selector(kindChanged), for: .valueChanged)
        segmented.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmented)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.register(BillCell.self, forCellReuseIdentifier: BillCell.reuseID)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "暂无记录"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            segmented.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            segmented.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            segmented.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            segmented.heightAnchor.constraint(equalToConstant: 32),

            tableView.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    /// 当前月份,格式 `yyyy-MM`
    private static func currentMonth() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM"
        return formatter.string(from: Date())
    }

    @objc private func kindChanged() {
        guard let kind = BillKind(rawValue: segmented.selectedSegmentIndex) else { return }
        currentKind = kind

        if loadedKinds.contains(kind) {
            Task { await load(kind: kind) }
        } else {
            sections = []
            tableView.reloadData()
            emptyLabel.isHidden = true
            Task { await load(kind: kind) }
        }
    }

    // MARK: - 数据

    private func load(kind: BillKind) async {
        do {
            // 后端签名 `integralList(inOut, monthDay)` / `diamondTwoList(inOut, monthDay)`
            // —— 没有分页参数,按月查。
            let page = try await APIClient.shared.request(
                Endpoint(
                    path: kind.path,
                    method: .get,
                    parameters: Endpoint.params(("monthDay", Self.currentMonth()))
                ),
                as: PageResult<JSONObject>.self
            )

            let bills = page.items.map(WalletBill.init)
            let grouped = BillSection.group(bills)

            await MainActor.run {
                // 用户可能在请求返回前切了 Tab,别把数据画到错的分类上
                guard kind == currentKind else { return }
                loadedKinds.insert(kind)
                sections = grouped
                tableView.reloadData()
                emptyLabel.isHidden = !grouped.isEmpty
            }
        } catch {
            await MainActor.run {
                guard kind == currentKind else { return }
                emptyLabel.text = (error as? LocalizedError)?.errorDescription ?? "加载失败"
                emptyLabel.isHidden = false
            }
        }
    }
}

// MARK: - 列表

extension BillListViewController: UITableViewDataSource {

    func numberOfSections(in tableView: UITableView) -> Int {
        sections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections[section].bills.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        sections[section].date
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: BillCell.reuseID, for: indexPath)
        guard let cell = cell as? BillCell else { return cell }
        cell.configure(with: sections[indexPath.section].bills[indexPath.row])
        return cell
    }
}

// MARK: - 单元格

private final class BillCell: UITableViewCell {

    static let reuseID = "BillCell"

    private let titleLabel = UILabel()
    private let timeLabel = UILabel()
    private let amountLabel = UILabel()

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
        contentView.layer.cornerRadius = Theme.Metric.cornerSmall

        titleLabel.font = Theme.Font.body
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(timeLabel)

        amountLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        amountLabel.textAlignment = .right
        amountLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(amountLabel)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: amountLabel.leadingAnchor, constant: -8),

            timeLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            timeLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),

            amountLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            amountLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])

        contentView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16).isActive = true
        contentView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16).isActive = true
        contentView.topAnchor.constraint(equalTo: topAnchor, constant: 3).isActive = true
        contentView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3).isActive = true
    }

    func configure(with bill: WalletBill) {
        titleLabel.text = bill.title
        // 只显示到分钟,秒对用户没意义
        timeLabel.text = String(bill.time.prefix(16))
        amountLabel.text = bill.amountText
        amountLabel.textColor = bill.isIncome ? Theme.Color.success : Theme.Color.textPrimary
    }
}
