import UIKit

/// 房间流水(安卓 `RoomFlowActivity` + `RoomFlowDetailsActivity`)。
///
/// 总览 `direct/directSeeding/roomWater` 一次返回六个周期;
/// 明细 `roomWaterList` 按 `type`(1 今日 / 2 昨日 / 3 本周 / 4 上周 / 5 本月 / 6 上月)查询。
final class RoomWaterViewController: BaseViewController {

    private let roomId: String
    private let segmented = UISegmentedControl(items: RoomWaterType.allCases.map(\.title))
    private let overviewLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var overview: RoomWaterOverview?
    private var records: [RoomWaterRecord] = []
    private var selectedType: RoomWaterType = .today
    private var isLoading = false

    init(roomId: String) {
        self.roomId = roomId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "房间流水"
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

        overviewLabel.font = Theme.Font.footnote
        overviewLabel.textColor = Theme.Color.textSecondary
        overviewLabel.numberOfLines = 0
        overviewLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(overviewLabel)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "water")
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "该时段还没有流水"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center

        NSLayoutConstraint.activate([
            segmented.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            segmented.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            segmented.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            segmented.heightAnchor.constraint(equalToConstant: 32),

            overviewLabel.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 12),
            overviewLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            overviewLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            tableView.topAnchor.constraint(equalTo: overviewLabel.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    @objc private func pullToRefresh() { load() }

    @objc private func typeChanged() {
        guard let type = RoomWaterType(rawValue: segmented.selectedSegmentIndex + 1) else { return }
        selectedType = type
        loadList()
    }

    private func load() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            do {
                let overview = try await RoomManageService.fetchWater(roomId: roomId)
                let records = try await RoomManageService.fetchWaterList(roomId: roomId,
                                                                         type: selectedType)
                await MainActor.run {
                    self.isLoading = false
                    self.overview = overview
                    self.records = records
                    self.refreshControl.endRefreshing()
                    self.renderOverview()
                    self.tableView.reloadData()
                    self.tableView.backgroundView = records.isEmpty ? self.emptyLabel : nil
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

    private func loadList() {
        Task {
            do {
                let records = try await RoomManageService.fetchWaterList(roomId: roomId,
                                                                         type: selectedType)
                await MainActor.run {
                    self.records = records
                    self.tableView.reloadData()
                    self.tableView.backgroundView = records.isEmpty ? self.emptyLabel : nil
                }
            } catch {
                await MainActor.run { self.showError(error) }
            }
        }
    }

    private func renderOverview() {
        guard let overview else {
            overviewLabel.text = ""
            return
        }
        overviewLabel.text = [
            "今日：\(overview.today)",
            "昨日：\(overview.yesterday)",
            "本周：\(overview.thisWeek)",
            "上周：\(overview.lastWeek)",
            "本月：\(overview.thisMonth)",
            "上月：\(overview.lastMonth)"
        ].joined(separator: "    ")
    }
}

extension RoomWaterViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        records.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "water", for: indexPath)
        guard records.indices.contains(indexPath.row) else { return cell }
        let record = records[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = record.nickname
        content.secondaryText = record.showId.map { "ID: \($0)" }
        content.textProperties.font = Theme.Font.body
        content.textProperties.color = Theme.Color.textPrimary
        content.secondaryTextProperties.font = Theme.Font.caption
        content.secondaryTextProperties.color = Theme.Color.textTertiary
        cell.contentConfiguration = content
        cell.backgroundColor = .clear

        let value = UILabel()
        value.text = record.diamondNum
        value.font = Theme.Font.bodyMedium
        value.textColor = Theme.Color.gold
        cell.accessoryView = value
        return cell
    }
}
