import UIKit
import PhotosUI

/// 开播页(安卓 `CreateRoom` / `CreateChatRoom` / `SelectRoomType` 的合并版)。
///
/// 安卓把「建房」拆成 4 个 Activity + 2 个选标签页,流程是:
/// 选房型 → 选标签 → 填标题/封面 → 创建。
/// iOS 合成一页,一次填完 —— 对用户更短,对维护更简单。
final class BroadcastSetupViewController: BaseViewController {

    private let titleField = UITextField()
    private let kindControl = UISegmentedControl(items: LivePublishService.RoomKind.allCases.map(\.title))
    private let tagControl = UISegmentedControl(items: ["加载中"])
    private let passwordField = UITextField()
    private let coverView = UIImageView()
    private let coverButton = UIButton(type: .system)
    private let publishButton = UIButton(type: .system)

    private var kinds = LivePublishService.RoomKind.allCases
    private var tagIds: [String] = []
    private var liveRoomId: String?
    /// 新建房间时选的封面。后端 `release` 的 `image` 是必填项。
    private var coverData: Data?
    /// 复用上一次房间的封面 URL(没重新选图时直接用)。
    private var coverRemoteURL: String?
    /// 右上角「房间号」生成的靓号,建房时随 `directShowId` 提交。
    private var generatedShowId: String?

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
                    if !showId.isEmpty {
                        self.generatedShowId = showId
                    }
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

        // 增加封面/密码后表单变长,用滚动容器避免小屏装不下。
        let scrollView = UIScrollView()
        scrollView.keyboardDismissMode = .onDrag
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        let card = UIView()
        card.backgroundColor = UIColor(hex: 0x0C2A1D)
        card.layer.cornerRadius = 12
        card.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(card)

        let titleLabel = UILabel()
        titleLabel.text = "房间标题"
        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = .white
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(titleLabel)

        configureField(titleField, placeholder: "给房间起个名字")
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

        let coverLabel = UILabel()
        coverLabel.text = "房间封面"
        coverLabel.font = Theme.Font.bodyMedium
        coverLabel.textColor = .white
        coverLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(coverLabel)

        coverView.contentMode = .scaleAspectFill
        coverView.clipsToBounds = true
        coverView.layer.cornerRadius = 8
        coverView.backgroundColor = UIColor(white: 1, alpha: 0.08)
        coverView.image = UIImage(systemName: "photo")
        coverView.tintColor = UIColor(white: 1, alpha: 0.4)
        coverView.translatesAutoresizingMaskIntoConstraints = false
        coverView.widthAnchor.constraint(equalToConstant: 72).isActive = true
        coverView.heightAnchor.constraint(equalToConstant: 72).isActive = true

        coverButton.setTitle("选择封面", for: .normal)
        coverButton.titleLabel?.font = Theme.Font.footnote
        coverButton.setTitleColor(Theme.Color.androidAccent, for: .normal)
        coverButton.addTarget(self, action: #selector(coverTapped), for: .touchUpInside)

        let coverStack = UIStackView(arrangedSubviews: [coverView, coverButton])
        coverStack.axis = .horizontal
        coverStack.alignment = .center
        coverStack.spacing = 12
        coverStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(coverStack)

        let passwordLabel = UILabel()
        passwordLabel.text = "房间密码（选填）"
        passwordLabel.font = Theme.Font.bodyMedium
        passwordLabel.textColor = .white
        passwordLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(passwordLabel)

        configureField(passwordField, placeholder: "不设密码可留空")
        passwordField.isSecureTextEntry = true
        card.addSubview(passwordField)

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
        scrollView.addSubview(publishButton)

        NSLayoutConstraint.activate([
            background.topAnchor.constraint(equalTo: view.topAnchor),
            background.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            background.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            background.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            card.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            card.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -12),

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

            coverLabel.topAnchor.constraint(equalTo: kindControl.bottomAnchor, constant: 18),
            coverLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),

            coverStack.topAnchor.constraint(equalTo: coverLabel.bottomAnchor, constant: 8),
            coverStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            coverStack.trailingAnchor.constraint(lessThanOrEqualTo: card.trailingAnchor, constant: -16),

            passwordLabel.topAnchor.constraint(equalTo: coverStack.bottomAnchor, constant: 18),
            passwordLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),

            passwordField.topAnchor.constraint(equalTo: passwordLabel.bottomAnchor, constant: 8),
            passwordField.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            passwordField.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            passwordField.heightAnchor.constraint(equalToConstant: 40),

            tagLabel.topAnchor.constraint(equalTo: passwordField.bottomAnchor, constant: 18),
            tagLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),

            tagControl.topAnchor.constraint(equalTo: tagLabel.bottomAnchor, constant: 8),
            tagControl.leadingAnchor.constraint(equalTo: kindControl.leadingAnchor),
            tagControl.trailingAnchor.constraint(equalTo: kindControl.trailingAnchor),
            tagControl.heightAnchor.constraint(equalToConstant: 34),
            tagControl.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18),

            publishButton.topAnchor.constraint(equalTo: card.bottomAnchor, constant: 24),
            publishButton.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 24),
            publishButton.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -24),
            publishButton.heightAnchor.constraint(equalToConstant: 44),
            publishButton.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24)
        ])
    }

    private func configureField(_ field: UITextField, placeholder: String) {
        field.placeholder = placeholder
        field.font = Theme.Font.body
        field.textColor = .white
        field.backgroundColor = UIColor(white: 1, alpha: 0.08)
        field.layer.cornerRadius = 8
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 1))
        field.leftViewMode = .always
        field.translatesAutoresizingMaskIntoConstraints = false
    }

    @objc private func coverTapped() {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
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
        ) {
            let lastTitle = last.string("title") ?? ""
            let lastImage = last.string("image") ?? ""
            await MainActor.run {
                if (self.titleField.text ?? "").isEmpty, !lastTitle.isEmpty {
                    self.titleField.text = lastTitle
                }
                if self.coverData == nil, self.coverRemoteURL == nil, !lastImage.isEmpty {
                    self.coverRemoteURL = lastImage
                    self.coverView.setImage(url: URL(string: lastImage))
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
        let password = (passwordField.text ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard coverData != nil || (coverRemoteURL?.isEmpty == false) else {
            showToast("请选择房间封面")
            return
        }

        publishButton.isEnabled = false
        showLoading("创建中")
        Task {
            do {
                try await LivePublishService.judge(kind: kind)
                let imageURL: String
                if let data = coverData {
                    imageURL = try await Uploader.uploadImage(data, fileName: "room_cover.jpg")
                } else if let remote = coverRemoteURL, !remote.isEmpty {
                    imageURL = remote
                } else {
                    throw APIError.business(code: -1, message: "请选择房间封面")
                }
                let roomId = try await LivePublishService.publish(
                    title: title,
                    kind: kind,
                    tagsId: tagId,
                    image: imageURL,
                    showId: generatedShowId,
                    password: password
                )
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

extension BroadcastSetupViewController: PHPickerViewControllerDelegate {

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider,
              provider.canLoadObject(ofClass: UIImage.self) else { return }
        provider.loadObject(ofClass: UIImage.self) { [weak self] object, error in
            guard let self else { return }
            if let error {
                DispatchQueue.main.async {
                    self.showToast("读取图片失败：\(error.localizedDescription)")
                }
                return
            }
            guard let image = object as? UIImage,
                  let data = image.jpegData(compressionQuality: 0.85) else {
                DispatchQueue.main.async { self.showToast("图片处理失败") }
                return
            }
            DispatchQueue.main.async {
                self.coverData = data
                self.coverRemoteURL = nil
                self.coverView.image = image
            }
        }
    }
}
