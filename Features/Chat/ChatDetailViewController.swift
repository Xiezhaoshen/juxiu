import UIKit
import PhotosUI

/// 私信聊天页。
///
/// 对应安卓 TUIKit 的 `TUIC2CChatViewController` /
/// `ChatUserDetailsActivity` 进入的单聊页面。
///
/// 这里不引 TUIKit,直接用 V2TIM 的 C2C 接口:
/// 支持文本、图片、历史消息、未读数清零。朋友圈/语音/视频通话等
/// 扩展能力等真机跑通基础聊天后再评估。
final class ChatDetailViewController: BaseViewController {

    private let peerId: String
    private var peerName: String
    private var peerAvatar: String?
    private let service = ChatService.shared

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let inputBar = UIView()
    private let textField = UITextField()
    private let sendButton = UIButton(type: .system)
    private let imageButton = UIButton(type: .system)
    private let emojiButton = UIButton(type: .system)

    private var messages: [PrivateChatMessage] = []
    private var messageObserver: UUID?

    init(peerId: String, peerName: String?, peerAvatar: String?) {
        self.peerId = peerId
        let trimmed = peerName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.peerName = trimmed.isEmpty ? "私信" : trimmed
        self.peerAvatar = peerAvatar
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = peerName
        setupUI()
        setupKeyboard()

        service.start()
        messageObserver = service.addMessageObserver({ [weak self] message in
            self?.handleIncoming(message)
        })

        if AuthManager.shared.isLoggedIn {
            loadHistory()
        } else {
            textField.isEnabled = false
            textField.placeholder = "登录后发消息"
            updateSendButton()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        service.markRead(userId: peerId)
    }

    deinit {
        if let observer = messageObserver {
            service.removeMessageObserver(observer)
        }
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - UI

    private func setupUI() {
        let background = Theme.androidBackground()
        background.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(background)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 80
        tableView.keyboardDismissMode = .onDrag
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(PrivateChatMessageCell.self, forCellReuseIdentifier: PrivateChatMessageCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        inputBar.backgroundColor = Theme.Color.androidBar
        inputBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(inputBar)

        imageButton.setImage(UIImage(systemName: "photo"), for: .normal)
        imageButton.tintColor = Theme.Color.androidAccent
        imageButton.addTarget(self, action: #selector(imageTapped), for: .touchUpInside)
        imageButton.translatesAutoresizingMaskIntoConstraints = false
        inputBar.addSubview(imageButton)

        emojiButton.setImage(UIImage(systemName: "face.smiling"), for: .normal)
        emojiButton.tintColor = Theme.Color.androidAccent
        emojiButton.addTarget(self, action: #selector(emojiTapped), for: .touchUpInside)
        emojiButton.translatesAutoresizingMaskIntoConstraints = false
        inputBar.addSubview(emojiButton)

        textField.font = Theme.Font.body
        textField.textColor = .white
        textField.backgroundColor = Theme.Color.surfaceElevated
        textField.layer.cornerRadius = 18
        textField.returnKeyType = .send
        textField.clearButtonMode = .whileEditing
        textField.attributedPlaceholder = NSAttributedString(
            string: "发消息…",
            attributes: [.foregroundColor: UIColor.white.withAlphaComponent(0.45)]
        )
        let leftPadding = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 1))
        textField.leftView = leftPadding
        textField.leftViewMode = .always
        textField.delegate = self
        textField.addTarget(self, action: #selector(textChanged), for: .editingChanged)
        textField.translatesAutoresizingMaskIntoConstraints = false
        inputBar.addSubview(textField)

        sendButton.setTitle("发送", for: .normal)
        sendButton.titleLabel?.font = Theme.Font.bodyMedium
        sendButton.setTitleColor(UIColor(hex: 0x0A1F15), for: .normal)
        sendButton.backgroundColor = Theme.Color.androidAccent
        sendButton.layer.cornerRadius = 18
        sendButton.addTarget(self, action: #selector(sendTapped), for: .touchUpInside)
        sendButton.translatesAutoresizingMaskIntoConstraints = false
        inputBar.addSubview(sendButton)

        let topLine = UIView()
        topLine.backgroundColor = Theme.Color.separator
        topLine.translatesAutoresizingMaskIntoConstraints = false
        inputBar.addSubview(topLine)

        NSLayoutConstraint.activate([
            background.topAnchor.constraint(equalTo: view.topAnchor),
            background.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            background.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            background.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: inputBar.topAnchor),

            inputBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            inputBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            inputBar.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            inputBar.heightAnchor.constraint(equalToConstant: 56),

            topLine.topAnchor.constraint(equalTo: inputBar.topAnchor),
            topLine.leadingAnchor.constraint(equalTo: inputBar.leadingAnchor),
            topLine.trailingAnchor.constraint(equalTo: inputBar.trailingAnchor),
            topLine.heightAnchor.constraint(equalToConstant: 0.5),

            imageButton.leadingAnchor.constraint(equalTo: inputBar.leadingAnchor, constant: 10),
            imageButton.centerYAnchor.constraint(equalTo: inputBar.centerYAnchor),
            imageButton.widthAnchor.constraint(equalToConstant: 36),
            imageButton.heightAnchor.constraint(equalToConstant: 36),

            emojiButton.leadingAnchor.constraint(equalTo: imageButton.trailingAnchor, constant: 2),
            emojiButton.centerYAnchor.constraint(equalTo: inputBar.centerYAnchor),
            emojiButton.widthAnchor.constraint(equalToConstant: 32),
            emojiButton.heightAnchor.constraint(equalToConstant: 36),

            textField.leadingAnchor.constraint(equalTo: emojiButton.trailingAnchor, constant: 6),
            textField.centerYAnchor.constraint(equalTo: inputBar.centerYAnchor),
            textField.heightAnchor.constraint(equalToConstant: 36),

            sendButton.leadingAnchor.constraint(equalTo: textField.trailingAnchor, constant: 8),
            sendButton.trailingAnchor.constraint(equalTo: inputBar.trailingAnchor, constant: -10),
            sendButton.centerYAnchor.constraint(equalTo: inputBar.centerYAnchor),
            sendButton.widthAnchor.constraint(equalToConstant: 58),
            sendButton.heightAnchor.constraint(equalToConstant: 36)
        ])

        updateSendButton()
    }

    private func setupKeyboard() {
        view.keyboardLayoutGuide.followsUndockedKeyboard = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillShow),
            name: UIResponder.keyboardWillShowNotification,
            object: nil
        )
    }

    @objc private func keyboardWillShow() {
        DispatchQueue.main.async { [weak self] in
            self?.scrollToBottom(animated: true)
        }
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        loadHistory()
    }

    private func loadHistory() {
        guard AuthManager.shared.isLoggedIn else {
            refreshControl.endRefreshing()
            return
        }
        service.loadHistory(userId: peerId) { [weak self] result in
            guard let self else { return }
            self.refreshControl.endRefreshing()
            switch result {
            case .success(let items):
                self.messages = items
                self.tableView.reloadData()
                self.scrollToBottom(animated: false)
                self.service.markRead(userId: self.peerId)
            case .failure(let error):
                if self.messages.isEmpty {
                    self.showError(error)
                }
            }
        }
    }

    private func handleIncoming(_ message: PrivateChatMessage) {
        guard message.peerId == peerId else { return }
        guard !messages.contains(where: { $0.id == message.id }) else { return }
        messages.append(message)
        tableView.reloadData()
        scrollToBottom(animated: true)
        service.markRead(userId: peerId)
    }

    private func appendLocal(_ message: PrivateChatMessage) {
        guard !messages.contains(where: { $0.id == message.id }) else { return }
        messages.append(message)
        tableView.reloadData()
        scrollToBottom(animated: true)
    }

    private func scrollToBottom(animated: Bool) {
        guard !messages.isEmpty else { return }
        let indexPath = IndexPath(row: messages.count - 1, section: 0)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.messages.count > indexPath.row else { return }
            self.tableView.scrollToRow(at: indexPath, at: .bottom, animated: animated)
        }
    }

    // MARK: - 发送

    @objc private func textChanged() {
        updateSendButton()
    }

    private func updateSendButton() {
        let hasText = !(textField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let enabled = AuthManager.shared.isLoggedIn && hasText
        sendButton.isEnabled = enabled
        sendButton.alpha = enabled ? 1 : 0.4
    }

    @objc private func sendTapped() {
        let text = (textField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        sendButton.isEnabled = false
        sendButton.alpha = 0.4

        service.sendText(text, to: peerId) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let message):
                self.textField.text = ""
                self.appendLocal(message)
            case .failure(let error):
                self.showError(error)
            }
            self.updateSendButton()
        }
    }

    @objc private func emojiTapped() {
        view.endEditing(true)
        let picker = MemePickerViewController()
        picker.onSelect = { [weak self] item in
            self?.sendMeme(item)
        }
        let nav = UINavigationController(rootViewController: picker)
        picker.title = "表情包"
        picker.navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close,
            target: self,
            action: #selector(closeMemePicker)
        )
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium()]
            sheet.prefersGrabberVisible = true
        }
        present(nav, animated: true)
    }

    @objc private func closeMemePicker() {
        presentedViewController?.dismiss(animated: true)
    }

    private func sendMeme(_ item: MemeItem) {
        presentedViewController?.dismiss(animated: true)
        guard let url = item.imageURL else {
            showToast("表情图片地址无效")
            return
        }
        showLoading("发送中")
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                await MainActor.run {
                    self.hideLoading()
                    self.sendImageData(data)
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    @objc private func imageTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    private func sendImageData(_ data: Data) {
        service.sendImage(data, to: peerId) { [weak self] result in
            switch result {
            case .success(let message):
                self?.appendLocal(message)
            case .failure(let error):
                self?.showError(error)
            }
        }
    }
}

// MARK: - 表格

extension ChatDetailViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        messages.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: PrivateChatMessageCell.reuseID,
                                                for: indexPath)
        guard let cell = cell as? PrivateChatMessageCell,
              messages.indices.contains(indexPath.row) else {
            return cell
        }

        let message = messages[indexPath.row]
        let previous = indexPath.row > 0 ? messages[indexPath.row - 1].timestamp : nil
        let showTime = ChatTimeFormatter.shouldShowTime(previous: previous, current: message.timestamp)
        let avatar = message.isSelf
            ? AuthManager.shared.currentUser?.image
            : peerAvatar
        cell.configure(with: message, avatarURL: avatar, showTime: showTime)
        return cell
    }
}

// MARK: - 输入与选图

extension ChatDetailViewController: UITextFieldDelegate {

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        sendTapped()
        return true
    }
}

extension ChatDetailViewController: PHPickerViewControllerDelegate {

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider,
              provider.canLoadObject(ofClass: UIImage.self) else {
            return
        }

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
                DispatchQueue.main.async {
                    self.showToast("图片处理失败")
                }
                return
            }
            DispatchQueue.main.async {
                self.sendImageData(data)
            }
        }
    }
}
