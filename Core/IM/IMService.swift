import Foundation

#if canImport(ImSDK_Plus)
import ImSDK_Plus
#elseif canImport(TXIMSDK_Plus_iOS)
import TXIMSDK_Plus_iOS
#endif

/// 腾讯云 IM 封装 + 房间信令协议。
///
/// **这是直播间的神经系统。** Android 端用 94 个自定义消息 `cmd`
/// (`RoomCustomMessage.java`)驱动公屏、礼物、麦位、PK、红包、进场动画……
/// 服务端没有自研长连接,全部依赖 IM 群消息。
///
/// 群 ID 规则(必须与后端 `createGroup` 一致):`"hzyy" + roomId`
final class IMService: NSObject {

    static let shared = IMService()

    /// 房间群消息回调
    var onRoomCustomMessage: ((_ groupId: String, _ sender: String, _ cmd: String, _ payload: [String: Any]) -> Void)?
    /// 海底探险游戏群(`hzyy_game_seabed`)消息回调。
    /// 安卓通过同一个群转发 `sync_seabed_rewards` / `sync_play` 等游戏状态。
    var onSeabedMessage: ((_ cmd: String, _ payload: [String: Any]) -> Void)?
    var onLoginStateChanged: ((_ connected: Bool) -> Void)?

    /// 海底探险游戏群 ID,必须与 Android `RoomCustomMessage.HZYY_GAME_SEABED` 一致。
    static let seabedGroupId = "hzyy_game_seabed"

    private(set) var isConnected = false

    private override init() {
        super.init()
    }

    // MARK: - 初始化

    func initialize() {
        guard AppConfig.tencentSDKAppID > 0 else {
            Log.warn("IM 未配置 SDKAppID,消息能力降级")
            return
        }
        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        let config = V2TIMSDKConfig()
        // 枚举值是 V2TIM_LOG_INFO,Swift 里用 `.LOG_INFO`
        config.logLevel = .LOG_INFO

        // 实测签名:`- (BOOL)initSDK:(int)sdkAppID config:(V2TIMSDKConfig*)config;`
        // Swift 导入时第一个参数**不带标签**(方法名 initSDK 已经吃掉它);
        // 写成 `initSDK(sdkAppID:config:)` 会报 extraneous argument label。
        // 它也不接成功/失败回调,只返回一个 Bool,监听器要另外 add。
        let ok = V2TIMManager.sharedInstance()?.initSDK(AppConfig.tencentSDKAppID,
                                                      config: config) ?? false
        if ok {
            Log.imLog("IM initSDK 成功")
            addListeners()
        } else {
            Log.error("IM initSDK 失败(AppID=\(AppConfig.tencentSDKAppID))")
        }
        #else
        Log.warn("IM SDK 未安装,需执行 `pod install`")
        #endif
    }

    // MARK: - 登录

    /// 用本地缓存的 userSig 登录 IM。userSig 由服务端签发,随登录接口返回。
    func loginWithCachedCredentials() {
        guard let userId = TokenStore.shared.userId,
              let userSig = TokenStore.shared.imUserSig else {
            Log.imLog("缺少 userId 或 userSig,跳过 IM 登录")
            return
        }
        login(userId: userId, userSig: userSig)
    }

    func login(userId: String, userSig: String) {
        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        // 实测签名:`login(userID:userSig:succ:fail:)` —— 两个回调都带标签,不能都用尾随闭包
        V2TIMManager.sharedInstance()?.login(
            userID: userId,
            userSig: userSig,
            succ: { [weak self] in
                Log.imLog("IM 登录成功 \(userId)")
                self?.isConnected = true
                self?.onLoginStateChanged?(true)
            },
            fail: { [weak self] code, message in
                Log.error("IM 登录失败 \(code) \(message ?? "")")
                self?.isConnected = false
                self?.onLoginStateChanged?(false)
            }
        )
        #else
        Log.warn("IM SDK 未安装,跳过登录")
        #endif
    }

    func logout() {
        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        V2TIMManager.sharedInstance()?.logout(succ: nil, fail: nil)
        #endif
        isConnected = false
    }

    // MARK: - 房间

    func joinRoom(_ roomId: String) {
        let groupId = Self.groupId(for: roomId)
        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        // 实测签名:`joinGroup(groupID:msg:succ:fail:)` —— msg 是必传参数
        V2TIMManager.sharedInstance()?.joinGroup(
            groupID: groupId,
            msg: "进入直播间",
            succ: {
                Log.imLog("加入房间群 \(groupId)")
            },
            fail: { code, message in
                Log.error("加入房间群失败 \(code) \(message ?? "")")
            }
        )
        #else
        Log.warn("IM SDK 未安装,跳过 joinRoom \(groupId)")
        #endif
    }

    func leaveRoom(_ roomId: String) {
        let groupId = Self.groupId(for: roomId)
        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        V2TIMManager.sharedInstance()?.quitGroup(groupID: groupId, succ: nil, fail: nil)
        #endif
        _ = groupId
    }

    // MARK: - 海底探险游戏群

    /// 加入海底探险游戏通知群。游戏弹窗及房间内需要接收游戏广播时调用。
    func joinSeabedGroup() {
        let groupId = Self.seabedGroupId
        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        V2TIMManager.sharedInstance()?.joinGroup(
            groupID: groupId,
            msg: "加入游戏群",
            succ: { Log.imLog("加入海底游戏群 \(groupId)") },
            fail: { code, message in Log.error("加入海底游戏群失败 \(code) \(message ?? "")") }
        )
        #else
        Log.warn("IM SDK 未安装,跳过 joinSeabedGroup")
        #endif
    }

    func leaveSeabedGroup() {
        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        V2TIMManager.sharedInstance()?.quitGroup(groupID: Self.seabedGroupId, succ: nil, fail: nil)
        #endif
    }

    /// 发送房间自定义消息。
    func sendRoomMessage(roomId: String, cmd: String, payload: [String: Any] = [:]) {
        let groupId = Self.groupId(for: roomId)
        var body = payload
        body["cmd"] = cmd

        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }

        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        let elem = V2TIMCustomElem()
        elem.data = data
        // 实测签名:`sendGroupCustomMessage(customData:to:priority:succ:fail:)`
        V2TIMManager.sharedInstance()?.sendGroupCustomMessage(
            customData: data,
            to: groupId,
            priority: .PRIORITY_NORMAL,
            succ: {
                Log.imLog("发送信令 \(cmd)")
            },
            fail: { code, message in
                Log.error("发送信令失败 \(cmd) \(code) \(message ?? "")")
            }
        )
        #else
        Log.debug("信令(模拟) \(cmd) \(body)")
        #endif
    }

    static func groupId(for roomId: String) -> String {
        LiveService.roomIdPrefix + roomId
    }

    // MARK: - 监听

    private func addListeners() {
        #if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
        V2TIMManager.sharedInstance()?.addSimpleMsgListener(listener: self)
        #endif
    }
}

// MARK: - 信令协议

extension IMService {

    /// 房间信令 `cmd`。取自 Android `RoomCustomMessage`(94 个常量),
    /// 这里只列当前已接入的,新增时请对照 Android 常量名。
    enum Cmd: String {
        case chatMessage = "chat_msg"
        /// 图片公屏(Android `RoomCustomMessage.CHAT_MSG_IMG`),载荷里 `imgUrl` 是图片地址。
        case chatImage = "chat_msg_img"
        /// 带 @ 的公屏(Android `CHAT_MSG_AT`),`targetUserName` 是被 @ 的人。
        case chatAt = "chat_msg_at"
        /// 房间公告 / 平台公告(Android `ROOM_NOTIFY` / `ROOM_NOTIFY_ANNOUNCEMENT`)。
        case roomAnnouncement = "room_announcement"
        case platformAnnouncement = "pt_room_announcement"
        /// 跟随进房 / 关注主播(Android `MESSAGE_INTO_ROOM_FOLLOW` / `ATTENTION_USER`)。
        case enterRoomFollow = "message_into_room_follow"
        case attentionUser = "attention_user"
        case sendGift = "send_gift"
        case sendGiftSVGA = "send_gift_svga"
        case enterRoom = "message_into_room"
        case quitRoom = "quit_room"
        case roomOnline = "room_online"
        case kickRoom = "kick_room"
        case estoppel = "estoppel"
        case cancelEstoppel = "cancel_estoppel"

        // 麦位
        case applyUpWheat = "apply_up_wheat"
        case upWheat = "up_wheat"
        case layWheat = "lay_wheat"
        case barleyList = "barley_list"
        case inviteUpWheat = "invite_up_wheat"
        case refreshUpWheat = "refresh_up_wheat"

        // 房间音乐 / KTV 状态同步
        case startPlay = "start_play"
        case stopPlay = "stop_play"
        case startSing = "start_sing"
        case stopSing = "stop_sing"

        // PK
        case inviteRoomPk = "invite_room_pk"
        case agreeRoomPk = "agree_room_pk"
        case refuseRoomPk = "refuse_room_pk"
        case pkStart = "in_pk_start"
        case pkSync = "sync_pk_data"
        case pkStop = "in_pk_advance_stop"
        case penaltyStart = "in_penalty_start"
        case penaltyStop = "in_penalty_stop"
    }
}

#if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
extension IMService: V2TIMSimpleMsgListener {

    func onRecvGroupCustomMessage(_ groupID: String,
                                  sender: V2TIMGroupMemberInfo,
                                  customElem: V2TIMCustomElem) {
        guard let data = customElem.data,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        let cmd = object["cmd"] as? String ?? ""
        let senderId = sender.userID ?? ""
        if groupID == Self.seabedGroupId {
            onSeabedMessage?(cmd, object)
            return
        }
        onRoomCustomMessage?(groupID, senderId, cmd, object)
    }
}
#endif
