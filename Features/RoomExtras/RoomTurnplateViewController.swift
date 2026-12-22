import UIKit

/// 房间大转盘(安卓 `TurntablePop` / `TurntableRecordPop`)。
final class RoomTurnplateViewController: BaseViewController {

    private let roomId: String
    private let countsLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var plates: [TurnplateItem] = []
    private var counts: [TurnplateGoldCount] = []
    private var isLoading = false
    private var isMutating = false

    init(roomId: String) {
        self.roomId = roomId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "大转盘"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "抽奖记录",
            style: .plain,
            target: self,
            action: #selector(recordsTapped)
        )
        setupUI()
        load()
    }

    private func setupUI() {
        countsLabel.font = Theme.Font.footnote
        countsLabel.textColor = Theme.Color.textSecondary
        countsLabel.numberOfLines = 0
        countsLabel.text = "抽奖次数读取中…"
        countsLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(countsLabel)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 68
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "turnplate")
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "暂无可用的转盘"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center

        NSLayoutConstraint.activate([
            countsLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            countsLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            countsLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            tableView.topAnchor.constraint(equalTo: countsLabel.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    @objc private func pullToRefresh() { load() }

    private func load() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            async let list = RoomTurnplateService.fetchList()
            async let golds = RoomTurnplateService.fetchGoldCounts()
            do {
                var items = try await list
                let counts = try await golds
                if items.isEmpty {
                    if let current = try await RoomTurnplateService.fetchCurrent() {
                        items = [current]
                    }
                }
                await MainActor.run {
                    self.isLoading = false
                    self.plates = items
                    self.counts = counts
                    self.refreshControl.endRefreshing()
                    self.renderCounts()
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

    private func renderCounts() {
        let available = counts.filter { $0.count > 0 }
        if available.isEmpty {
            countsLabel.text = "当前没有可用的抽奖次数"
        } else {
            countsLabel.text = "可用抽奖次数：" + available
                .map { "\($0.goldNum) 金币 × \($0.count)" }
                .joined(separator: "，")
        }
    }

    @objc private func recordsTapped() {
        showLoading("加载记录")
        Task {
            do {
                let records = try await RoomTurnplateService.fetchRecords()
                await MainActor.run {
                    self.hideLoading()
                    let message = records.isEmpty
                        ? "还没有抽奖记录"
                        : records.map { item in
                            let name = item.string("turnplateName", "name") ?? "奖品"
                            let time = item.string("createTime") ?? ""
                            return "抽中 \(name)  \(time)"
                        }.joined(separator: "\n")
                    let alert = UIAlertController(title: "我的抽奖记录",
                                                  message: message,
                                                  preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "知道了", style: .default))
                    self.present(alert, animated: true)
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    @objc private func lotteryTapped(_ sender: UIButton) {
        guard !isMutating, plates.indices.contains(sender.tag) else { return }
        let plate = plates[sender.tag]
        guard !plate.id.isEmpty else {
            showToast("转盘缺少 ID")
            return
        }
        let alert = UIAlertController(title: "抽奖",
                                      message: "每抽消耗 \(plate.goldNum) 金币，请输入抽取次数",
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "次数"
            field.keyboardType = .numberPad
            field.text = "1"
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "抽奖", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let text = (alert?.textFields?.first?.text ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let num = Int(text), num > 0, num <= 99 else {
                self.showToast("请输入 1~99 的抽奖次数")
                return
            }
            self.lottery(plate, num: num)
        })
        present(alert, animated: true)
    }

    private func lottery(_ plate: TurnplateItem, num: Int) {
        guard !isMutating else { return }
        isMutating = true
        showLoading("抽奖中")
        Task {
            do {
                let results = try await RoomTurnplateService.lottery(roomId: roomId,
                                                                     turnplateId: plate.id,
                                                                     num: num)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    let names = results.compactMap { $0.string("name") }
                    let message = names.isEmpty ? "抽奖完成" : "抽中：" + names.joined(separator: "、")
                    let alert = UIAlertController(title: "抽奖结果",
                                                  message: message,
                                                  preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "好的", style: .default))
                    self.present(alert, animated: true)
                    self.load()
                }
            } catch {
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }
}

extension RoomTurnplateViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        plates.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "turnplate", for: indexPath)
        guard plates.indices.contains(indexPath.row) else { return cell }
        let plate = plates[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = plate.name
        let prizes = plate.prizeNames.joined(separator: " / ")
        content.secondaryText = prizes.isEmpty
            ? "每抽 \(plate.goldNum) 金币"
            : "每抽 \(plate.goldNum) 金币 · \(prizes)"
        content.textProperties.font = Theme.Font.body
        content.textProperties.color = Theme.Color.textPrimary
        content.secondaryTextProperties.font = Theme.Font.caption
        content.secondaryTextProperties.color = Theme.Color.textTertiary
        content.secondaryTextProperties.numberOfLines = 1
        cell.contentConfiguration = content
        cell.backgroundColor = .clear

        let button = UIButton(type: .system)
        button.setTitle("抽奖", for: .normal)
        button.titleLabel?.font = Theme.Font.footnote
        button.setTitleColor(Theme.Color.brand, for: .normal)
        button.tag = indexPath.row
        button.addTarget(self, action: #selector(lotteryTapped(_:)), for: .touchUpInside)
        cell.accessoryView = button
        return cell
    }
}
