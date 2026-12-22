import UIKit

/// 开播页(安卓 `CreateRoom` / `CreateChatRoom` / `SelectRoomType` 的合并版)。
///
/// 安卓把「建房」拆成 4 个 Activity + 2 个选标签页,流程是:
/// 选房型 → 选标签 → 填标题/封面 → 创建。
/// iOS 合成一页,一次填完 —— 对用户更短,对维护更简单。
final class BroadcastSetupViewController: BaseViewController {

    private let titleField = UITextField()
    private let kindControl = UISegmentedControl(items: LivePublishService.RoomKind.allCases.map(\.title))
    private let tagControl = UISegmentedControl(items: ["加载中"])
    private let publishButton = UIButton(type: .system)

    private var kinds = LivePublishService.RoomKind.allCases
    private var tagIds: [String] = []
    private var liveRoomId: String?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "开播"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "房间号",
            style: .plain,
            target: self,
            action: #selector(generateShowIdTapped)
        )
        setupUI()
        Task { await load() }
    }

    @objc private func generateShowIdTapped() {
        showLoading("生成房间号")
        Task {
            do {
                let showId = try await RoomManageService.generateShowId()
                await MainActor.run {
                    self.hideLoading()
                    let alert = UIAlertController(title: "房间号",
                                                  message: showId.isEmpty ? "后台未返回房间号" : showId,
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

    // MARK: - UI

    private func setupUI() {
        let background = Theme.androidBackground()
        background.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(background)

        let card = UIView()
        card.backgroundColor = UIColor(hex: 0x0C2A1D)
        card.layer.cornerRadius = 12
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)

        let titleLabel = UILabel()
        titleLabel.text = "房间标题"
        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = .white
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(titleLabel)

        titleField.placeholder = "给房间起个名字"
        titleField.font = Theme.Font.body
        titleField.textColor = .white
        titleField.backgroundColor = UIColor(white: 1, alpha: 0.08)
        titleField.layer.cornerRadius = 8
        titleField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 1))
        titleField.leftViewMode = .always
        titleField.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(titleField)

        let kindLabel = UILabel()
        kindLabel.text = "房间类型"
        kindLabel.font = Theme.Font.bodyMedium
        kindLabel.textColor = .white
        kindLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(kindLabel)

        kindControl.selectedSegmentIndex = 0
        kindControl.selectedSegmentTintColor = Theme.Color.androidAccent
        kindControl.setTitleTextAttributes([.foregroundColor: Theme.Color.androidBgTop], for: .selected)
        kindControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .normal)
        kindControl.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(kindControl)

        let tagLabel = UILabel()
        tagLabel.text = "房间标签"
        tagLabel.font = Theme.Font.bodyMedium
        tagLabel.textColor = .white
        tagLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(tagLabel)

        tagControl.selectedSegmentIndex = UISegmentedControl.noSegment
        tagControl.selectedSegmentTintColor = Theme.Color.androidAccent
        tagControl.setTitleTextAttributes([.foregroundColor: Theme.Color.androidBgTop], for: .selected)
        tagControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .normal)
        tagControl.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(tagControl)

        publishButton.setTitle("开始直播", for: .normal)
        publishButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .bold)
        publishButton.setTitleColor(Theme.Color.androidBgTop, for: .normal)
        publishButton.backgroundColor = Theme.Color.androidAccent
        publishButton.layer.cornerRadius = 22
        publishButton.addTarget(self, action: #selector(publishTapped), for: .touchUpInside)
        publishButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(publishButton)

        NSLayoutConstraint.activate([
            background.topAnchor.constraint(equalTo: view.topAnchor),
            background.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            background.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            background.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            card.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),

            titleField.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            titleField.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            titleField.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            titleField.heightAnchor.constraint(equalToConstant: 40),

            kindLabel.topAnchor.constraint(equalTo: titleField.bottomAnchor, constant: 18),
            kindLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),

            kindControl.topAnchor.constraint(equalTo: kindLabel.bottomAnchor, constant: 8),
            kindControl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            kindControl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            kindControl.heightAnchor.constraint(equalToConstant: 34),

            tagLabel.topAnchor.constraint(equalTo: kindControl.bottomAnchor, constant: 18),
            tagLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),

            tagControl.topAnchor.constraint(equalTo: tagLabel.bottomAnchor, constant: 8),
            tagControl.leadingAnchor.constraint(equalTo: kindControl.leadingAnchor),
            tagControl.trailingAnchor.constraint(equalTo: kindControl.trailingAnchor),
            tagControl.heightAnchor.constraint(equalToConstant: 34),
            tagControl.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18),

            publishButton.topAnchor.constraint(equalTo: card.bottomAnchor, constant: 24),
            publishButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            publishButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            publishButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    // MARK: - 数据

    private func load() async {
        // 已经在播 → 直接给「进入房间」，不再走创建流程
        // 注:Swift 5 的 `try?` 会拍平可选嵌套,所以这里 `try? await` 直接得到 `String?`,
        // 别再写第二个 `let roomId` —— 那样编译器会说 String 不是可选。
        if let roomId = try? await LivePublishService.currentLiveRoomId() {
            await MainActor.run {
                liveRoomId = roomId
                publishButton.setTitle("你正在直播中 · 进入房间", for: .normal)
            }
        }

        do {
            let tags = try await HomeViewModel.fetchTags()
            let pairs = tags.compactMap { tag -> (String, String)? in
                let name = (tag["tagsTitle"] as? String) ?? (tag["title"] as? String) ?? ""
                let id = (tag["id"] as? String) ?? ""
                guard !name.isEmpty, !id.isEmpty else { return nil }
                return (id, name)
            }
            await MainActor.run {
                tagIds = pairs.map(\.0)
                tagControl.removeAllSegments()
                if pairs.isEmpty {
                    tagControl.insertSegment(withTitle: "无标签", at: 0, animated: false)
                } else {
                    for (index, pair) in pairs.enumerated() {
                        tagControl.insertSegment(withTitle: pair.1, at: index, animated: false)
                    }
                }
                tagControl.selectedSegmentIndex = 0
            }
        } catch {
            Log.warn("开播页标签拉取失败:\(error.localizedDescription)")
        }

        // 安卓开播页会拉「上一次的直播间」自动填入标题。
        let kinds = LivePublishService.RoomKind.allCases
        let currentKind = kinds.indices.contains(kindControl.selectedSegmentIndex)
            ? kinds[kindControl.selectedSegmentIndex]
            : .live
        let directType = currentKind == .live ? 0 : 1
        if let last = try? await RoomManageService.fetchLastDirect(
            directType: directType,
            directTypeId: "\(currentKind.rawValue)"
        ), let title = last.string("title"), !title.isEmpty {
            await MainActor.run {
                if (self.titleField.text ?? "").isEmpty {
                    self.titleField.text = title
                }
            }
        }
    }

    // MARK: - 动作

    @objc private func publishTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }

        if let liveRoomId {
            enterRoom(liveRoomId)
            return
        }

        let title = (titleField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            showToast("请填写房间标题")
            return
        }

        let kinds = LivePublishService.RoomKind.allCases
        let kind = kinds.indices.contains(kindControl.selectedSegmentIndex)
            ? kinds[kindControl.selectedSegmentIndex]
            : .live
        let tagId = tagIds.indices.contains(tagControl.selectedSegmentIndex)
            ? tagIds[tagControl.selectedSegmentIndex]
            : nil

        publishButton.isEnabled = false
        showLoading("创建中")
        Task {
            do {
                try await LivePublishService.judge(kind: kind)
                let roomId = try await LivePublishService.publish(title: title, kind: kind, tagsId: tagId)
                await MainActor.run {
                    hideLoading()
                    publishButton.isEnabled = true
                    enterRoom(roomId)
                }
            } catch {
                await MainActor.run {
                    hideLoading()
                    publishButton.isEnabled = true
                    showError(error)
                }
            }
        }
    }

    private func enterRoom(_ roomId: String) {
        let room = RoomViewController(roomId: roomId, anchorUserId: nil)
        room.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(room, animated: true)
    }
}
