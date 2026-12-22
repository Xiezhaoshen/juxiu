import Foundation

#if canImport(ImSDK_Plus)
import ImSDK_Plus
#elseif canImport(TXIMSDK_Plus_iOS)
import TXIMSDK_Plus_iOS
#endif

/// 私信相关错误。把 SDK 的 `code/desc` 包进业务错误里,
/// 页面直接 `showError` 就能给用户一个能看懂的原因。
enum ChatServiceError: LocalizedError {
    case sdkUnavailable
    case notConfigured
    case notLoggedIn
    case invalidPeer
    case emptyMessage
    case imageEncodeFailed
    case loadConversationsFailed(Int32, String)
    case loadHistoryFailed(Int32, String)
    case sendTextFailed(Int32, String)
    case sendImageFailed(Int32, String)

    var errorDescription: String? {
        switch self {
        case .sdkUnavailable:
            return "IM SDK 尚未安装，暂时无法使用私信"
        case .notConfigured:
            return "腾讯云 IM 尚未配置"
        case .notLoggedIn:
            return "请先登录"
        case .invalidPeer:
            return "对方用户不存在"
        case .emptyMessage:
            return "消息不能为空"
        case .imageEncodeFailed:
            return "图片处理失败"
        case .loadConversationsFailed(let code, let message):
            return "加载私信会话失败（\(code)）" + suffix(message)
        case .loadHistoryFailed(let code, let message):
            return "加载聊天记录失败（\(code)）" + suffix(message)
        case .sendTextFailed(let code, let message):
            return "发送失败（\(code)）" + suffix(message)
        case .sendImageFailed(let code, let message):
            return "图片发送失败（\(code)）" + suffix(message)
        }
    }

    private func suffix(_ message: String) -> String {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "" : "：\(trimmed)"
    }
}

/// 私信服务。
///
/// 直接使用腾讯 IM 的 V2 API,不引入 TUIKit:
/// - 会话列表:`getConversationList(nextSeq:count:succ:fail:)`
/// - 历史消息:`getC2CHistoryMessageList(userID:count:lastMsg:succ:fail:)`
/// - 发送文本:`sendC2CTextMessage(text:to:succ:fail:)`
/// - 发送图片:`createImageMessage(imagePath:)` + `sendMessage(...)`
///
/// 页面不直接碰 SDK:SDK 类型也都被关在 `#if canImport` 里,
/// 这样没有 Pod 的测试机 / CI 仍然能编译并通过静态检查。
final class ChatService: NSObject {

    static let shared = ChatService()

    private var started = false

    /// 观察者注册表:一个页面(会话列表)订阅会话变化,另一个(聊天页)订阅新消息。
    /// 用 token 而不是单个 closure,是为了页面析构后能精确注销,
    /// 也避免两个页面互相覆盖对方的回调。
    private var conversationObservers: [UUID: () -> Void] = [:]
    private var messageObservers: [UUID: (PrivateChatMessage) -> Void] = [:]

    private override init() {
        super.init()
    }

    // MARK: - 生命周期

    /// 注册 IM 监听器并确保当前登录态已连上 IM 长连接。
    ///
    /// App 启动时会调用一次;页面里再次调用是幂等的。
    func start() {
        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        guard AppConfig.tencentSDKAppID > 0 else {
            Log.warn("IM SDKAppID 未配置，私信不可用")
            return
        }
        guard !started else { return }
        started = true

        // 不覆盖别人已有的回调:启动时把原回调串进来。
        let previous = IMService.shared.onLoginStateChanged
        IMService.shared.onLoginStateChanged = { [weak self] connected in
            previous?(connected)
            guard connected else { return }
            self?.notifyConversationsChanged()
        }

        guard let manager = V2TIMManager.sharedInstance() else { return }
        manager.addConversationListener(listener: self)
        manager.addAdvancedMsgListener(listener: self)

        // 冷启动恢复登录态时,AuthManager 只恢复本地 token,并不会自动登录 IM。
        // 私信依赖 IM 长连接,所以这里补上;已连接时不做任何事。
        if !IMService.shared.isConnected {
            IMService.shared.loginWithCachedCredentials()
        }
        #else
        Log.warn("IM SDK 未安装,需执行 `pod install` 后私信才能使用")
        #endif
    }

    // MARK: - 观察者

    @discardableResult
    func addConversationObserver(_ handler: @escaping () -> Void) -> UUID {
        let token = UUID()
        conversationObservers[token] = handler
        return token
    }

    func removeConversationObserver(_ token: UUID) {
        conversationObservers.removeValue(forKey: token)
    }

    @discardableResult
    func addMessageObserver(_ handler: @escaping (PrivateChatMessage) -> Void) -> UUID {
        let token = UUID()
        messageObservers[token] = handler
        return token
    }

    func removeMessageObserver(_ token: UUID) {
        messageObservers.removeValue(forKey: token)
    }

    // MARK: - 会话与历史

    func loadConversations(completion: @escaping (Result<[PrivateChatConversation], Error>) -> Void) {
        start()
        guard AuthManager.shared.isLoggedIn else {
            Self.complete(completion, with: .failure(ChatServiceError.notLoggedIn))
            return
        }
        guard AppConfig.tencentSDKAppID > 0 else {
            Self.complete(completion, with: .failure(ChatServiceError.notConfigured))
            return
        }

        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        V2TIMManager.sharedInstance()?.getConversationList(
            nextSeq: 0,
            count: 100,
            succ: { list, _, _ in
                let conversations = (list ?? [])
                    .filter {
                        let conversationID = $0.conversationID ?? ""
                        let userID = $0.userID ?? ""
                        return conversationID.hasPrefix("c2c_") && !userID.isEmpty
                    }
                    .map { Self.mapConversation($0) }
                Self.complete(completion, with: .success(conversations))
            },
            fail: { code, message in
                Self.complete(completion, with: .failure(
                    ChatServiceError.loadConversationsFailed(code, message ?? "")
                ))
            }
        )
        #else
        Self.complete(completion, with: .failure(ChatServiceError.sdkUnavailable))
        #endif
    }

    func loadHistory(userId: String,
                     count: Int = 30,
                     completion: @escaping (Result<[PrivateChatMessage], Error>) -> Void) {
        start()
        guard AuthManager.shared.isLoggedIn else {
            Self.complete(completion, with: .failure(ChatServiceError.notLoggedIn))
            return
        }
        guard !userId.isEmpty else {
            Self.complete(completion, with: .failure(ChatServiceError.invalidPeer))
            return
        }
        guard AppConfig.tencentSDKAppID > 0 else {
            Self.complete(completion, with: .failure(ChatServiceError.notConfigured))
            return
        }

        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        V2TIMManager.sharedInstance()?.getC2CHistoryMessageList(
            userID: userId,
            count: Int32(count),
            lastMsg: nil,
            succ: { messages in
                let items = (messages ?? [])
                    .map { Self.mapMessage($0, peerId: userId) }
                    .sorted { $0.timestamp < $1.timestamp }
                Self.complete(completion, with: .success(items))
            },
            fail: { code, message in
                Self.complete(completion, with: .failure(
                    ChatServiceError.loadHistoryFailed(code, message ?? "")
                ))
            }
        )
        #else
        Self.complete(completion, with: .failure(ChatServiceError.sdkUnavailable))
        #endif
    }

    // MARK: - 发送

    func sendText(_ text: String,
                  to userId: String,
                  completion: @escaping (Result<PrivateChatMessage, Error>) -> Void) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            Self.complete(completion, with: .failure(ChatServiceError.emptyMessage))
            return
        }
        guard !userId.isEmpty else {
            Self.complete(completion, with: .failure(ChatServiceError.invalidPeer))
            return
        }
        guard AuthManager.shared.isLoggedIn else {
            Self.complete(completion, with: .failure(ChatServiceError.notLoggedIn))
            return
        }
        guard AppConfig.tencentSDKAppID > 0 else {
            Self.complete(completion, with: .failure(ChatServiceError.notConfigured))
            return
        }

        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        let localMessage = PrivateChatMessage(
            id: UUID().uuidString,
            peerId: userId,
            isSelf: true,
            timestamp: Date(),
            kind: .text(trimmed)
        )
        _ = V2TIMManager.sharedInstance()?.sendC2CTextMessage(
            text: trimmed,
            to: userId,
            succ: {
                Self.complete(completion, with: .success(localMessage))
                ChatService.shared.notifyConversationsChanged()
            },
            fail: { code, errorMessage in
                Self.complete(completion, with: .failure(
                    ChatServiceError.sendTextFailed(code, errorMessage ?? "")
                ))
            }
        )
        #else
        Self.complete(completion, with: .failure(ChatServiceError.sdkUnavailable))
        #endif
    }

    func sendImage(_ data: Data,
                   to userId: String,
                   completion: @escaping (Result<PrivateChatMessage, Error>) -> Void) {
        guard !data.isEmpty else {
            Self.complete(completion, with: .failure(ChatServiceError.imageEncodeFailed))
            return
        }
        guard !userId.isEmpty else {
            Self.complete(completion, with: .failure(ChatServiceError.invalidPeer))
            return
        }
        guard AuthManager.shared.isLoggedIn else {
            Self.complete(completion, with: .failure(ChatServiceError.notLoggedIn))
            return
        }
        guard AppConfig.tencentSDKAppID > 0 else {
            Self.complete(completion, with: .failure(ChatServiceError.notConfigured))
            return
        }

        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        guard let path = Self.saveImage(data) else {
            Self.complete(completion, with: .failure(ChatServiceError.imageEncodeFailed))
            return
        }

        guard let sdkMessage = V2TIMManager.sharedInstance()?.createImageMessage(imagePath: path) else {
            Self.complete(completion, with: .failure(ChatServiceError.imageEncodeFailed))
            return
        }
        _ = V2TIMManager.sharedInstance()?.sendMessage(
            message: sdkMessage,
            userID: userId,
            groupID: nil,
            option: nil,
            progress: nil,
            succ: {
                let localMessage = PrivateChatMessage(
                    id: UUID().uuidString,
                    peerId: userId,
                    isSelf: true,
                    timestamp: Date(),
                    kind: .image(remoteURL: nil, localPath: path)
                )
                Self.complete(completion, with: .success(localMessage))
                ChatService.shared.notifyConversationsChanged()
            },
            fail: { code, errorMessage in
                Self.complete(completion, with: .failure(
                    ChatServiceError.sendImageFailed(code, errorMessage ?? "")
                ))
            }
        )
        #else
        Self.complete(completion, with: .failure(ChatServiceError.sdkUnavailable))
        #endif
    }

    /// 清理该会话的未读数(进入聊天页 / 收到新消息时调用)。
    ///
    /// `cleanTimestamp` / `cleanSequence` 传 0 表示把这个会话的未读数清空。
    func markRead(userId: String) {
        guard !userId.isEmpty, AuthManager.shared.isLoggedIn else { return }
        guard AppConfig.tencentSDKAppID > 0 else { return }

        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        V2TIMManager.sharedInstance()?.cleanConversationUnreadMessageCount(
            conversationID: "c2c_\(userId)",
            cleanTimestamp: 0,
            cleanSequence: 0,
            succ: nil,
            fail: nil
        )
        #endif
    }

    // MARK: - 内部广播

    private func notifyConversationsChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // 复制一份,避免某个观察者在回调里注销自己时改动正在遍历的字典。
            for handler in Array(self.conversationObservers.values) {
                handler()
            }
        }
    }

    private func notifyMessage(_ message: PrivateChatMessage) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            for handler in Array(self.messageObservers.values) {
                handler(message)
            }
        }
    }
}

// MARK: - 完成回调

private extension ChatService {

    /// 全部完成回调统一回主线程,页面代码不用再手动切线程。
    static func complete<T>(_ completion: @escaping (Result<T, Error>) -> Void,
                            with result: Result<T, Error>) {
        DispatchQueue.main.async {
            completion(result)
        }
    }
}

// MARK: - 腾讯 IM 模型转换

#if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
private extension ChatService {

    static func mapConversation(_ conversation: V2TIMConversation) -> PrivateChatConversation {
        let peerId = conversation.userID ?? ""
        let last = conversation.lastMessage
        // IM 会话的 showName/faceUrl 有时为空(对方没在腾讯侧设置资料),
        // 这时退而用最后一条「对方发来的消息」里带的昵称/头像。
        let lastFromPeer = last?.isSelf == false
        let rawName = (conversation.showName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let peerNick = lastFromPeer ? (last?.nickName ?? "") : ""
        let title = rawName.isEmpty ? (peerNick.isEmpty ? peerId : peerNick) : rawName
        let rawAvatar = (conversation.faceUrl ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let peerAvatar = lastFromPeer ? (last?.faceURL ?? "") : ""
        let avatar = rawAvatar.isEmpty ? peerAvatar : rawAvatar

        return PrivateChatConversation(
            id: conversation.conversationID ?? "c2c_\(peerId)",
            peerId: peerId,
            title: title,
            avatarURL: avatar.isEmpty ? nil : avatar,
            lastMessage: previewText(for: last),
            lastDate: last?.timestamp,
            unreadCount: Int(conversation.unreadCount)
        )
    }

    static func mapMessage(_ message: V2TIMMessage, peerId: String) -> PrivateChatMessage {
        let id = message.msgID ?? "msg-\(UUID().uuidString)"
        let timestamp = message.timestamp ?? Date()

        if let text = message.textElem?.text {
            return PrivateChatMessage(id: id, peerId: peerId, isSelf: message.isSelf,
                               timestamp: timestamp, kind: .text(text))
        }

        if let image = message.imageElem {
            let images = image.imageList ?? []
            // 优先缩略图(枚举原始值 2),其次大图(4),最后任意一张。
            let target = images.first(where: { $0.type.rawValue == 2 })
                ?? images.first(where: { $0.type.rawValue == 4 })
                ?? images.first
            let localPath = image.path.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
            return PrivateChatMessage(id: id, peerId: peerId, isSelf: message.isSelf,
                               timestamp: timestamp,
                               kind: .image(remoteURL: target?.url, localPath: localPath))
        }

        return PrivateChatMessage(id: id, peerId: peerId, isSelf: message.isSelf,
                           timestamp: timestamp, kind: .text("[暂不支持的消息]"))
    }

    static func previewText(for message: V2TIMMessage?) -> String {
        guard let message else { return "" }
        if let text = message.textElem?.text {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "[空消息]" : trimmed.replacingOccurrences(of: "\n", with: " ")
        }
        if message.imageElem != nil {
            return "[图片]"
        }
        return "[消息]"
    }

    static func saveImage(_ data: Data) -> String? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return nil
        }
        let directory = caches.appendingPathComponent("chat-images", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent("\(UUID().uuidString).jpg")
            try data.write(to: url, options: .atomic)
            return url.path
        } catch {
            Log.error("聊天图片写入失败:\(error.localizedDescription)")
            return nil
        }
    }
}

// MARK: - IM 回调

extension ChatService: V2TIMConversationListener {

    func onNewConversation(conversationList: [V2TIMConversation]!) {
        notifyConversationsChanged()
    }

    func onConversationChanged(conversationList: [V2TIMConversation]!) {
        notifyConversationsChanged()
    }

    func onConversationDeleted(conversationIDList: [String]!) {
        notifyConversationsChanged()
    }

    func onSyncServerFinish() {
        notifyConversationsChanged()
    }
}

extension ChatService: V2TIMAdvancedMsgListener {

    func onRecvNewMessage(msg: V2TIMMessage!) {
        guard let msg else { return }
        guard (msg.groupID ?? "").isEmpty else { return }
        guard let peerId = msg.userID, !peerId.isEmpty else { return }

        if !msg.isSelf {
            notifyMessage(Self.mapMessage(msg, peerId: peerId))
        }
        notifyConversationsChanged()
    }
}
#endif
