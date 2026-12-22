import UIKit

/// 我的房间详情(`direct/directSeeding/directRecordDetails`)。
final class RoomRecordDetailsViewController: BaseViewController {

    private let roomId: String
    private let textView = UITextView()
    private let refreshControl = UIRefreshControl()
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
        title = "房间详情"
        setupUI()
        load()
    }

    private func setupUI() {
        textView.backgroundColor = Theme.Color.surface
        textView.textColor = Theme.Color.textPrimary
        textView.font = Theme.Font.body
        textView.layer.cornerRadius = Theme.Metric.cornerMedium
        textView.isEditable = false
        textView.isScrollEnabled = true
        textView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        textView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(textView)

        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            textView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -12)
        ])
    }

    @objc private func pullToRefresh() { load() }

    private func load() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            do {
                let raw = try await RoomManageService.fetchRecordDetails(roomId: roomId)
                await MainActor.run {
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.textView.text = self.render(raw)
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.textView.text = "加载失败：\((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)"
                }
            }
        }
    }

    private func render(_ raw: JSONObject) -> String {
        let keys = ["title", "directShowId", "directType", "directStatus", "createTime",
                    "popularityNum", "userNum", "directBackdropId", "directTagsId"]
        let lines = keys.compactMap { key -> String? in
            guard let value = raw.string(key) else { return nil }
            return "\(key)：\(value)"
        }
        if !lines.isEmpty { return lines.joined(separator: "\n") }
        return raw.raw.map { "\($0.key)：\($0.value)" }.sorted().joined(separator: "\n")
    }
}
