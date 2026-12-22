import UIKit

/// 房间热度卡(安卓 `RoomHotCardActivity` / `RoomHotCardPop`)。
final class RoomHotCardViewController: BaseViewController {

    private let roomId: String
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var cards: [RoomDegreeCard] = []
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
        title = "热度卡"
        setupUI()
        load()
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 68
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "card")
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "暂无可用的热度卡"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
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
            do {
                let items = try await RoomManageService.fetchDegreeCards(roomId: roomId)
                await MainActor.run {
                    self.isLoading = false
                    self.cards = items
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

    @objc private func useTapped(_ sender: UIButton) {
        guard !isMutating, cards.indices.contains(sender.tag) else { return }
        let card = cards[sender.tag]
        guard card.count > 0 else {
            showToast("这张热度卡没有可用张数")
            return
        }
        let alert = UIAlertController(title: "使用热度卡",
                                      message: "每使用一张增加 \(card.heat) 热度值，当前 \(card.count) 张",
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "使用张数"
            field.keyboardType = .numberPad
            field.text = "1"
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let text = (alert?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let count = Int(text), count > 0, count <= card.count else {
                self.showToast("请输入不超过 \(card.count) 的张数")
                return
            }
            self.use(card, count: count)
        })
        present(alert, animated: true)
    }

    private func use(_ card: RoomDegreeCard, count: Int) {
        guard !isMutating else { return }
        isMutating = true
        showLoading("使用中")
        Task {
            do {
                try await RoomManageService.useDegreeCard(roomId: roomId,
                                                          cardId: card.id,
                                                          count: count)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("热度卡已使用")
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

extension RoomHotCardViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        cards.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "card", for: indexPath)
        guard cards.indices.contains(indexPath.row) else { return cell }
        let card = cards[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = card.name
        content.secondaryText = "\(card.heat) 热度值 · 剩余 \(card.count) 张"
        content.textProperties.font = Theme.Font.body
        content.textProperties.color = Theme.Color.textPrimary
        content.secondaryTextProperties.font = Theme.Font.caption
        content.secondaryTextProperties.color = Theme.Color.textTertiary
        cell.contentConfiguration = content
        cell.backgroundColor = .clear

        let button = UIButton(type: .system)
        button.setTitle("使用", for: .normal)
        button.titleLabel?.font = Theme.Font.footnote
        button.setTitleColor(Theme.Color.brand, for: .normal)
        button.tag = indexPath.row
        button.addTarget(self, action: #selector(useTapped(_:)), for: .touchUpInside)
        cell.accessoryView = button
        return cell
    }
}
