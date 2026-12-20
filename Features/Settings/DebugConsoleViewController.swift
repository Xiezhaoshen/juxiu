import UIKit

/// 接口自检台。
///
/// **这是 P0 最重要的一个页面。**
///
/// 原因:后端 467 个接口的字段命名并不统一(camelCase / snake_case 混用,
/// `data` 有时返回 `""` 或 `[]`),而 Android 客户端里散落着大量
/// `normalizeWheatBean` 这类手工归一化补丁。在没有真机跑通之前,
/// 任何「照着猜」写的 `Decodable` 结构体都可能在运行时解析失败。
///
/// 这个页面把真实报文原样打出来,用最快速度确认真实契约:
/// 1. 点一下就能验证 `TOKEN` 头是否生效、`code` 语义是否正确
/// 2. 直接看到 `rows` 里到底有哪些字段,再决定模型怎么写
/// 3. 出问题时可以把报文一键复制给后端同学
final class DebugConsoleViewController: BaseViewController {

    private struct Probe {
        let title: String
        let endpoint: Endpoint
    }

    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let statusLabel = UILabel()

    private lazy var probes: [Probe] = [
        Probe(title: "账号 · 获取 userSig",
              endpoint: Endpoint(path: API.Account.obtainUserSig)),
        Probe(title: "账号 · 我的信息",
              endpoint: Endpoint(path: API.Account.userCenter, method: .get)),
        Probe(title: "直播 · 房间列表(type=1)",
              endpoint: Endpoint(path: API.Live.roomList,
                                 parameters: Endpoint.params(("pageNum", 1), ("pageSize", 10), ("type", 1)),
                                 requiresAuth: AuthManager.shared.isLoggedIn)),
        Probe(title: "直播 · 房间标签",
              endpoint: Endpoint(path: API.Live.tags, method: .get)),
        Probe(title: "直播 · 观众列表(需填真实房间ID)",
              endpoint: Endpoint(path: "direct/directSeeding/viewsList",
                                 parameters: Endpoint.params(("directSeedingId", "请填房间ID"),
                                                             ("pageNum", 1),
                                                             ("pageSize", 20)))),
        Probe(title: "直播 · 房间贡献榜(需填真实房间ID)",
              endpoint: Endpoint(path: "ranking/ranking/directRankList", method: .get,
                                 parameters: Endpoint.params(("directId", "请填房间ID"),
                                                             ("type", 1),
                                                             ("pageNum", 1),
                                                             ("pageSize", 20)))),
        Probe(title: "礼物 · 房间礼物列表",
              endpoint: Endpoint(path: API.Gift.list, method: .get,
                                 parameters: Endpoint.params(("pageNum", 1), ("pageSize", 20)))),
        Probe(title: "充值 · 档位菜单",
              endpoint: Endpoint(path: API.Recharge.menu, method: .get,
                                 parameters: Endpoint.params(("type", 1), ("isPutaway", 1)),
                                 requiresAuth: false)),
        Probe(title: "配置 · 运营参数",
              // 实测:此接口只接受 GET,用 POST 会返回
              // `code:0 msg:"不支持POST请求方法，支持以下GET"`
              endpoint: Endpoint(path: API.Config.query,
                                 method: .get,
                                 parameters: Endpoint.params(("configGroup", "version"), ("configName", "version")),
                                 requiresAuth: false))
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "接口自检"
        setupUI()
    }

    private func setupUI() {
        let header = UIView()
        header.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = Theme.Font.caption
        statusLabel.textColor = Theme.Color.textSecondary
        statusLabel.numberOfLines = 0
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            statusLabel.topAnchor.constraint(equalTo: header.topAnchor, constant: 8),
            statusLabel.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -16),
            statusLabel.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -8)
        ])

        statusLabel.text = """
        Host: \(AppConfig.apiHost)
        Prefix: \(AppConfig.apiPathPrefix)
        Version: \(AppConfig.version)(\(AppConfig.build))
        Token: \(Log.mask(TokenStore.shared.token))
        userSig: \(TokenStore.shared.imUserSig == nil ? "无" : "已缓存")
        TencentSDKAppID: \(AppConfig.tencentSDKAppID > 0 ? "已配置" : "未配置")
        """

        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "probe")
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.tableHeaderView = header
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        // header 需要手动算高度
        header.frame = CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: 150)
        header.layoutIfNeeded()
        let height = header.systemLayoutSizeFitting(
            CGSize(width: UIScreen.main.bounds.width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
        header.frame.size.height = height
        tableView.tableHeaderView = header

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "清空", style: .plain, target: self, action: #selector(clearTapped)
        )
    }

    @objc private func clearTapped() {
        results.removeAll()
        tableView.reloadData()
    }

    private var results: [String: APIClient.Inspection] = [:]
    private var running: Set<String> = []

    // MARK: - 执行

    private func run(_ probe: Probe) {
        let key = probe.title
        guard !running.contains(key) else { return }
        running.insert(key)
        reloadRow(for: key)

        Task {
            do {
                let inspection = try await APIClient.shared.inspect(probe.endpoint)
                await MainActor.run {
                    results[key] = inspection
                    running.remove(key)
                    reloadRow(for: key)
                    presentResult(probe: probe, inspection: inspection)
                }
            } catch {
                await MainActor.run {
                    running.remove(key)
                    reloadRow(for: key)
                    showError(error)
                }
            }
        }
    }

    private func reloadRow(for key: String) {
        guard let index = probes.firstIndex(where: { $0.title == key }) else { return }
        tableView.reloadRows(at: [IndexPath(row: index, section: 0)], with: .none)
    }

    private func presentResult(probe: Probe, inspection: APIClient.Inspection) {
        let controller = UIViewController()
        controller.title = probe.title
        controller.view.backgroundColor = Theme.Color.background
        controller.view.accessibilityIdentifier = "api-inspection"

        let textView = UITextView()
        textView.backgroundColor = Theme.Color.surface
        textView.textColor = Theme.Color.textPrimary
        textView.font = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.text = """
        HTTP \(inspection.httpStatus) · code=\(inspection.code) · \(String(format: "%.0f", inspection.elapsed * 1000))ms
        msg: \(inspection.message)

        \(inspection.prettyJSON)
        """
        textView.isEditable = false
        textView.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(textView)

        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: controller.view.safeAreaLayoutGuide.topAnchor),
            textView.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor, constant: 8),
            textView.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor, constant: -8),
            textView.bottomAnchor.constraint(equalTo: controller.view.safeAreaLayoutGuide.bottomAnchor)
        ])

        controller.navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "复制", style: .plain, target: self, action: #selector(copyLast)
        )
        lastReport = textView.text
        navigationController?.pushViewController(controller, animated: true)
    }

    private var lastReport: String = ""

    @objc private func copyLast() {
        UIPasteboard.general.string = lastReport
        showToast("已复制")
    }
}

// MARK: - 表格

extension DebugConsoleViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        probes.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "probe", for: indexPath)
        let probe = probes[indexPath.row]

        var config = cell.defaultContentConfiguration()
        config.text = probe.title
        config.textProperties.color = Theme.Color.textPrimary
        config.textProperties.font = Theme.Font.body

        if running.contains(probe.title) {
            config.secondaryText = "请求中…"
        } else if let result = results[probe.title] {
            config.secondaryText = "code=\(result.code) · \(result.message)"
            config.secondaryTextProperties.color = result.code == AppConfig.successCode
                ? Theme.Color.success
                : Theme.Color.live
        } else {
            config.secondaryText = "点击执行"
            config.secondaryTextProperties.color = Theme.Color.textTertiary
        }

        cell.contentConfiguration = config
        cell.backgroundColor = Theme.Color.surface
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        run(probes[indexPath.row])
    }
}
