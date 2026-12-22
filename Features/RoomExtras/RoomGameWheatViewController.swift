import UIKit

/// 游戏麦位(`trigonal/trigonalGame/gameParleyList`)。
///
/// 顶部选择操作(上麦 / 下麦 / 开麦 / 关麦),点某一行对对应麦位执行。
final class RoomGameWheatViewController: BaseViewController {

    private enum Action: String, CaseIterable {
        case up = "上麦"
        case down = "下麦"
        case open = "开麦"
        case shut = "关麦"
    }

    private let roomId: String
    private let segmented = UISegmentedControl(items: Action.allCases.map(\.rawValue))
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var seats: [GameWheatSeat] = []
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
        title = "游戏麦位"
        setupUI()
        load()
    }

    private func setupUI() {
        segmented.selectedSegmentIndex = 0
        segmented.selectedSegmentTintColor = Theme.Color.brand
        segmented.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        segmented.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        segmented.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmented)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "gamewheat")
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "游戏麦位暂无数据"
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

    private func load() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            do {
                let items = try await RoomGameService.fetchWheat(roomId: roomId)
                await MainActor.run {
                    self.isLoading = false
                    self.seats = items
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

    private var currentAction: Action {
        let index = segmented.selectedSegmentIndex
        guard index >= 0, index < Action.allCases.count else { return .up }
        return Action.allCases[index]
    }

    private func perform(_ action: Action, seat: GameWheatSeat) {
        guard !isMutating else { return }
        isMutating = true
        showLoading(action.rawValue)
        Task {
            do {
                switch action {
                case .up: try await RoomGameService.upWheat(roomId: roomId, barleyNum: seat.barleyNum)
                case .down: try await RoomGameService.downWheat(roomId: roomId, barleyNum: seat.barleyNum)
                case .open: try await RoomGameService.openWheat(roomId: roomId, barleyNum: seat.barleyNum)
                case .shut: try await RoomGameService.shutWheat(roomId: roomId, barleyNum: seat.barleyNum)
                }
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("已\(action.rawValue)")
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

extension RoomGameWheatViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        seats.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "gamewheat", for: indexPath)
        guard seats.indices.contains(indexPath.row) else { return cell }
        let seat = seats[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = "\(seat.barleyNum) 号麦 · \(seat.nickname)"
        content.secondaryText = seat.isOpen ? "麦位已开" : "麦位已关"
        content.textProperties.font = Theme.Font.body
        content.textProperties.color = Theme.Color.textPrimary
        content.secondaryTextProperties.font = Theme.Font.caption
        content.secondaryTextProperties.color = Theme.Color.textTertiary
        cell.contentConfiguration = content
        cell.backgroundColor = .clear
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard seats.indices.contains(indexPath.row) else { return }
        perform(currentAction, seat: seats[indexPath.row])
    }
}
