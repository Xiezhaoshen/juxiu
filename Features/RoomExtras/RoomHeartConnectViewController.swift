import UIKit

/// 心动连线 / 星球房(安卓 `PlanetRoomView` 的 HTTP 部分)。
///
/// - `startHeartConnect(opType, roomId, status)` 推进阶段 / 延迟
/// - `queryDirectOtherInfo(directId)` 查询阶段、倒计时、心动值
/// - `setHeartRate(directId, goodFateId)` 设置良缘关系
/// - `handFailed(roomId)` 牵手失败
final class RoomHeartConnectViewController: BaseViewController {

    private let roomId: String
    private let infoLabel = UILabel()
    private let stageLabel = UILabel()
    private let nextButton = UIButton(type: .system)
    private let delayButton = UIButton(type: .system)
    private let failButton = UIButton(type: .system)
    private let relationButton = UIButton(type: .system)

    private var info: RoomHeartInfo?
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
        title = "心动连线"
        setupUI()
        load()
    }

    private func setupUI() {
        stageLabel.font = Theme.Font.headline
        stageLabel.textColor = Theme.Color.textPrimary
        stageLabel.textAlignment = .center
        stageLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stageLabel)

        infoLabel.font = Theme.Font.footnote
        infoLabel.textColor = Theme.Color.textSecondary
        infoLabel.numberOfLines = 0
        infoLabel.textAlignment = .center
        infoLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(infoLabel)

        configure(nextButton, title: "开始下一阶段", color: Theme.Color.brand)
        configure(delayButton, title: "延迟", color: Theme.Color.textSecondary)
        configure(failButton, title: "牵手失败", color: UIColor.systemRed)
        configure(relationButton, title: "设置良缘关系", color: Theme.Color.textSecondary)

        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)
        delayButton.addTarget(self, action: #selector(delayTapped), for: .touchUpInside)
        failButton.addTarget(self, action: #selector(failTapped), for: .touchUpInside)
        relationButton.addTarget(self, action: #selector(relationTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [nextButton, delayButton, relationButton, failButton])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stageLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 40),
            stageLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stageLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            infoLabel.topAnchor.constraint(equalTo: stageLabel.bottomAnchor, constant: 12),
            infoLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            infoLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            stack.topAnchor.constraint(equalTo: infoLabel.bottomAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])
    }

    private func configure(_ button: UIButton, title: String, color: UIColor) {
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.bodyMedium
        button.setTitleColor(color, for: .normal)
        button.backgroundColor = Theme.Color.surface
        button.layer.cornerRadius = 22
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
    }

    private func load() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            do {
                let info = try await RoomHeartService.fetchInfo(roomId: roomId)
                await MainActor.run {
                    self.isLoading = false
                    self.info = info
                    self.render()
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.showError(error)
                }
            }
        }
    }

    private func render() {
        guard let info else {
            stageLabel.text = "未知阶段"
            infoLabel.text = ""
            return
        }
        let stageText: String
        switch info.stage {
        case 1: stageText = "阶段一 · 邂逅"
        case 2: stageText = "阶段二 · 心动"
        case 3: stageText = "阶段三 · 关系设置"
        default: stageText = "当前阶段 \(info.stage)"
        }
        stageLabel.text = stageText
        var lines: [String] = []
        if let residue = info.residueTime, !residue.isEmpty {
            lines.append("剩余时间：\(residue)")
        }
        if let result = info.result, !result.isEmpty {
            lines.append("牵手结果：\(result == "1" ? "成功" : "失败")")
        }
        if !info.heartRateValues.isEmpty {
            lines.append("心动值：" + info.heartRateValues.joined(separator: " / "))
        }
        infoLabel.text = lines.joined(separator: "\n")
    }

    private func advance(status: String) {
        guard !isMutating, let info else { return }
        guard info.stage > 0 else {
            showToast("当前阶段未知")
            return
        }
        isMutating = true
        showLoading("处理中")
        Task {
            do {
                try await RoomHeartService.startConnect(roomId: roomId,
                                                        opType: "\(info.stage)",
                                                        status: status)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast(status == "1" ? "已开始下一阶段" : "已延迟")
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

    @objc private func nextTapped() { advance(status: "1") }
    @objc private func delayTapped() { advance(status: "2") }

    @objc private func failTapped() {
        guard !isMutating else { return }
        let alert = UIAlertController(title: "牵手失败",
                                      message: "确定标记本次牵手失败吗？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: .destructive) { [weak self] _ in
            guard let self, !self.isMutating else { return }
            self.isMutating = true
            self.showLoading("处理中")
            Task {
                do {
                    try await RoomHeartService.handFailed(roomId: self.roomId)
                    await MainActor.run {
                        self.isMutating = false
                        self.hideLoading()
                        self.showToast("已标记牵手失败")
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
        })
        present(alert, animated: true)
    }

    @objc private func relationTapped() {
        guard !isMutating else { return }
        showLoading("读取心动连线用户")
        Task {
            do {
                let users = try await UserExtendService.fetchLigatureUsers()
                await MainActor.run {
                    self.hideLoading()
                    let candidates = users.filter {
                        !($0.string("id", "userId", "goodFateId") ?? "").isEmpty
                    }
                    if candidates.isEmpty {
                        self.promptRelationId()
                    } else {
                        self.presentRelationPicker(candidates)
                    }
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func presentRelationPicker(_ users: [JSONObject]) {
        let alert = UIAlertController(title: "设置良缘关系", message: nil, preferredStyle: .actionSheet)
        for user in users {
            let id = user.string("id", "userId", "goodFateId") ?? ""
            let name = user.string("nickname", "nickName", "userName") ?? id
            alert.addAction(UIAlertAction(title: name, style: .default) { [weak self] _ in
                self?.setRelation(goodFateId: id)
            })
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let popover = alert.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        present(alert, animated: true)
    }

    private func promptRelationId() {
        let alert = UIAlertController(title: "设置良缘关系",
                                      message: "请输入良缘关系 ID",
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "goodFateId"
            field.keyboardType = .numberPad
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let value = (alert?.textFields?.first?.text ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else {
                self.showToast("请输入良缘关系 ID")
                return
            }
            self.setRelation(goodFateId: value)
        })
        present(alert, animated: true)
    }

    private func setRelation(goodFateId: String) {
        guard !isMutating else { return }
        isMutating = true
        showLoading("设置中")
        Task {
            do {
                try await RoomHeartService.setRelation(roomId: roomId, goodFateId: goodFateId)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("已设置良缘关系")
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
