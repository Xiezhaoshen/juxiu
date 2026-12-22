import UIKit

/// 房间福袋礼物列表(安卓礼物面板 category=2 的 `directLuckyBoxList`)。
final class RoomLuckyBoxViewController: BaseViewController {

    private let roomId: String
    private let recipientId: String
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var boxes: [RoomLuckyBox] = []
    private var isLoading = false
    private var isSending = false

    init(roomId: String, recipientId: String = "") {
        self.roomId = roomId
        self.recipientId = recipientId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "福袋礼物"
        setupUI()
        load()
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "lucky")
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "暂无福袋礼物"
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
                let items = try await RoomManageService.fetchLuckyBoxes(roomId: roomId)
                await MainActor.run {
                    self.isLoading = false
                    self.boxes = items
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

extension RoomLuckyBoxViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        boxes.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "lucky", for: indexPath)
        guard boxes.indices.contains(indexPath.row) else { return cell }
        let box = boxes[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = box.name
        content.secondaryText = "价格：\(box.price)"
        content.image = nil
        content.textProperties.font = Theme.Font.body
        content.textProperties.color = Theme.Color.textPrimary
        content.secondaryTextProperties.font = Theme.Font.caption
        content.secondaryTextProperties.color = Theme.Color.textTertiary
        cell.contentConfiguration = content
        cell.backgroundColor = .clear

        let button = UIButton(type: .system)
        button.setTitle("赠送", for: .normal)
        button.titleLabel?.font = Theme.Font.footnote
        button.setTitleColor(Theme.Color.brand, for: .normal)
        button.tag = indexPath.row
        button.addTarget(self, action: #selector(sendTapped(_:)), for: .touchUpInside)
        cell.accessoryView = button
        return cell
    }

    @objc private func sendTapped(_ sender: UIButton) {
        guard !isSending, boxes.indices.contains(sender.tag) else { return }
        guard !recipientId.isEmpty else {
            showToast("未找到收礼主播")
            return
        }
        let box = boxes[sender.tag]
        guard !box.id.isEmpty else {
            showToast("福袋缺少 ID")
            return
        }
        isSending = true
        showLoading("赠送中")
        Task {
            do {
                try await GiftActivityService.giveLuckyBox(roomId: roomId,
                                                           luckyBoxId: box.id,
                                                           count: 1,
                                                           toUserId: recipientId)
                await MainActor.run {
                    self.isSending = false
                    self.hideLoading()
                    self.showToast("已赠送 \(box.name)")
                }
            } catch {
                await MainActor.run {
                    self.isSending = false
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }
}
