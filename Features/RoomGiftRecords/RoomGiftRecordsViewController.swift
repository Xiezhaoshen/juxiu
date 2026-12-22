import UIKit

/// 直播间送礼记录。对应安卓 `RoomGiftRecodsPop`:
/// `direct/directSeeding/directSendGiftList`,分页 10 条。
final class RoomGiftRecordsViewController: BaseViewController {

    private let roomId: String
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var records: [RoomGiftRecord] = []
    private var page = 1
    private let pageSize = 10
    private var hasMore = false
    private var isLoading = false
    private var requestId = 0

    init(roomId: String) {
        self.roomId = roomId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "送礼记录"
        setupUI()
        load(reset: true)
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 72
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(RoomGiftRecordCell.self,
                           forCellReuseIdentifier: RoomGiftRecordCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.text = "还没有送礼记录"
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

    @objc private func pullToRefresh() {
        load(reset: true)
    }

    private func load(reset: Bool) {
        guard AuthManager.shared.isLoggedIn else {
            refreshControl.endRefreshing()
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
        isLoading = true

        Task {
            do {
                let result = try await RoomGiftRecordsService.fetch(roomId: roomId,
                                                                    page: targetPage,
                                                                    pageSize: pageSize)
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    if reset {
                        self.records = result.items
                        self.page = 1
                    } else {
                        self.records.append(contentsOf: result.items)
                        self.page = targetPage
                    }
                    self.hasMore = result.items.count >= self.pageSize
                    self.emptyLabel.isHidden = !self.records.isEmpty
                    self.tableView.reloadData()
                }
            } catch {
                await MainActor.run {
                    guard currentId == self.requestId else { return }
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.showError(error)
                }
            }
        }
    }
}

extension RoomGiftRecordsViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        records.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: RoomGiftRecordCell.reuseID,
                                                for: indexPath)
        if let cell = cell as? RoomGiftRecordCell, records.indices.contains(indexPath.row) {
            cell.configure(with: records[indexPath.row])
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard records.indices.contains(indexPath.row) else { return }
        let record = records[indexPath.row]
        guard !record.senderId.isEmpty else { return }
        let controller = UserProfileViewController(userId: record.senderId)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    func tableView(_ tableView: UITableView,
                   willDisplay cell: UITableViewCell,
                   forRowAt indexPath: IndexPath) {
        guard hasMore, !isLoading, indexPath.row >= records.count - 3 else { return }
        load(reset: false)
    }
}

private final class RoomGiftRecordCell: UITableViewCell {

    static let reuseID = "RoomGiftRecordCell"

    private let avatarView = UIImageView()
    private let titleLabel = UILabel()
    private let giftLabel = UILabel()
    private let amountLabel = UILabel()
    private let timeLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 18
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(avatarView)

        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        giftLabel.font = Theme.Font.footnote
        giftLabel.textColor = Theme.Color.textSecondary
        giftLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(giftLabel)

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(timeLabel)

        amountLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        amountLabel.textColor = Theme.Color.gold
        amountLabel.textAlignment = .right
        amountLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(amountLabel)

        NSLayoutConstraint.activate([
            avatarView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            avatarView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 36),
            avatarView.heightAnchor.constraint(equalToConstant: 36),

            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: amountLabel.leadingAnchor, constant: -8),

            giftLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            giftLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            giftLabel.trailingAnchor.constraint(lessThanOrEqualTo: amountLabel.leadingAnchor, constant: -8),

            timeLabel.topAnchor.constraint(equalTo: giftLabel.bottomAnchor, constant: 2),
            timeLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            timeLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),

            amountLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            amountLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with record: RoomGiftRecord) {
        avatarView.setImage(url: record.senderAvatar.flatMap(URL.init(string:)))
        titleLabel.text = record.title
        giftLabel.text = record.giftText
        timeLabel.text = record.showTime
        amountLabel.text = record.amountText
    }
}
