import UIKit

/// 我的等级。
///
/// 对应 Android `MyLevelActivity` + `MyLevelCharmFragment` / `MyLevelWealthFragment`。
/// 财富等级靠充值消费,魅力等级靠收到礼物。
final class LevelViewController: BaseViewController {

    private let segmented = UISegmentedControl(items: ["财富等级", "魅力等级"])
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let headerCard = UIView()
    private let currentLabel = UILabel()
    private let progressBar = UIProgressView(progressViewStyle: .default)
    private let progressLabel = UILabel()

    private var currentKind: LevelService.Kind = .wealth
    private var progress: LevelProgress?
    private var isLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "我的等级"
        setupUI()
        Task { await load(kind: .wealth) }
        Task {
            if let can = try? await UserExtendService.canClearLevel(), can {
                await MainActor.run {
                    self.navigationItem.rightBarButtonItem = UIBarButtonItem(
                        title: "清除等级",
                        style: .plain,
                        target: self,
                        action: #selector(clearLevelTapped)
                    )
                }
            }
        }
    }

    @objc private func clearLevelTapped() {
        let alert = UIAlertController(title: "清除等级",
                                      message: "确定清除当前\(currentKind == .wealth ? "财富" : "魅力")等级吗？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.showLoading("清除中")
            Task {
                do {
                    try await UserExtendService.clearLevel(kind: self.currentKind)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("等级已清除")
                        Task { await self.load(kind: self.currentKind) }
                    }
                } catch {
                    await MainActor.run {
                        self.hideLoading()
                        self.showError(error)
                    }
                }
            }
        })
        present(alert, animated: true)
    }

    private func setupUI() {
        segmented.selectedSegmentIndex = 0
        segmented.selectedSegmentTintColor = Theme.Color.brand
        segmented.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        segmented.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        segmented.addTarget(self, action: #selector(kindChanged), for: .valueChanged)
        segmented.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmented)

        buildHeader()

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 62
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "level")
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        tableView.tableHeaderView = headerCard

        NSLayoutConstraint.activate([
            segmented.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            segmented.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            segmented.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            segmented.heightAnchor.constraint(equalToConstant: 32),

            tableView.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func buildHeader() {
        headerCard.backgroundColor = Theme.Color.surface
        headerCard.layer.cornerRadius = Theme.Metric.cornerLarge
        headerCard.clipsToBounds = true

        currentLabel.font = UIFont.systemFont(ofSize: 20, weight: .bold)
        currentLabel.textColor = Theme.Color.gold
        currentLabel.translatesAutoresizingMaskIntoConstraints = false
        headerCard.addSubview(currentLabel)

        progressBar.progressTintColor = Theme.Color.brand
        progressBar.trackTintColor = Theme.Color.surfaceElevated
        progressBar.layer.cornerRadius = 3
        progressBar.clipsToBounds = true
        progressBar.translatesAutoresizingMaskIntoConstraints = false
        headerCard.addSubview(progressBar)

        progressLabel.font = Theme.Font.caption
        progressLabel.textColor = Theme.Color.textTertiary
        progressLabel.translatesAutoresizingMaskIntoConstraints = false
        headerCard.addSubview(progressLabel)

        NSLayoutConstraint.activate([
            currentLabel.topAnchor.constraint(equalTo: headerCard.topAnchor, constant: 20),
            currentLabel.leadingAnchor.constraint(equalTo: headerCard.leadingAnchor, constant: 20),

            progressBar.topAnchor.constraint(equalTo: currentLabel.bottomAnchor, constant: 14),
            progressBar.leadingAnchor.constraint(equalTo: headerCard.leadingAnchor, constant: 20),
            progressBar.trailingAnchor.constraint(equalTo: headerCard.trailingAnchor, constant: -20),
            progressBar.heightAnchor.constraint(equalToConstant: 6),

            progressLabel.topAnchor.constraint(equalTo: progressBar.bottomAnchor, constant: 8),
            progressLabel.leadingAnchor.constraint(equalTo: progressBar.leadingAnchor),
            progressLabel.bottomAnchor.constraint(equalTo: headerCard.bottomAnchor, constant: -18)
        ])

        // tableHeaderView 需要手动算高度
        let width = UIScreen.main.bounds.width - 32
        headerCard.frame = CGRect(x: 0, y: 0, width: width, height: 110)
    }

    // MARK: - 数据

    @objc private func kindChanged() {
        let kind: LevelService.Kind = segmented.selectedSegmentIndex == 0 ? .wealth : .charm
        currentKind = kind
        Task { await load(kind: kind) }
    }

    private func load(kind: LevelService.Kind) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            let loaded = try await LevelService.fetchProgress(kind: kind)
            await MainActor.run {
                guard kind == currentKind else { return }
                progress = loaded
                render()
            }
        } catch {
            await MainActor.run { showError(error) }
        }
    }

    private func render() {
        guard let progress else { return }

        currentLabel.text = progress.currentTier?.name ?? "暂无等级"
        progressBar.setProgress(Float(progress.progressRatio), animated: true)
        progressLabel.text = progress.progressText

        tableView.reloadData()
    }
}

// MARK: - 列表

extension LevelViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        progress?.tiers.count ?? 0
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "level", for: indexPath)
        guard let progress, progress.tiers.indices.contains(indexPath.row) else { return cell }

        let tier = progress.tiers[indexPath.row]
        let isCurrent = tier.level == progress.currentTier?.level
        let isReached = tier.threshold <= progress.currentValue

        var config = cell.defaultContentConfiguration()
        config.text = tier.name
        config.textProperties.color = isCurrent ? Theme.Color.gold : Theme.Color.textPrimary
        config.textProperties.font = isCurrent ? Theme.Font.bodyMedium : Theme.Font.body

        config.secondaryText = "\(LevelProgress.format(tier.threshold)) 门槛"
        config.secondaryTextProperties.color = isReached
            ? Theme.Color.textSecondary
            : Theme.Color.textTertiary

        cell.contentConfiguration = config
        cell.backgroundColor = isCurrent
            ? Theme.Color.brand.withAlphaComponent(0.12)
            : Theme.Color.surface
        cell.selectionStyle = .none
        return cell
    }
}
