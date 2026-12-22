import Foundation
import UIKit

#if canImport(TXLiteAVSDK_TRTC)
import TXLiteAVSDK_TRTC
#endif

/// 腾讯云 TRTC 封装。
///
/// 与 Android `TRTCCloudUtils` 的对应关系:
/// - `enterRoom(params, TRTC_APP_SCENE_LIVE)` → `enterRoom(_:appScene:)`
/// - `startRemoteView(userId, TRTC_VIDEO_STREAM_TYPE_BIG, view)` → `startRemoteView(_:streamType:view:)`
/// - `ConnectOtherRoom`(PK)→ `connectOtherRoom`
///
/// **关键设计差异**:房间号用 `strRoomId` 而不是 `roomId`。
/// 后端群 ID 规则是 `"hzyy" + roomId`(见 `ToolUtils` / `createGroup`),
/// 房间 ID 是字符串,Android 端也是 `params.strRoomId = "hzyy" + roomId`。
final class LiveService: NSObject {

    static let shared = LiveService()

    /// 房间号前缀,必须与后端 `createGroup("hzyy"+roomId)` 保持一致。
    static let roomIdPrefix = "hzyy"

    private(set) var isInRoom = false
    private(set) var currentRoomId: String?

    /// 远端用户画面可用/不可用
    var onRemoteVideoAvailable: ((_ userId: String, _ available: Bool) -> Void)?
    /// 进房结果,> 0 表示成功(毫秒耗时),< 0 表示错误码
    var onEnterRoom: ((_ result: Int) -> Void)?
    /// 被踢出/断线
    var onExitRoom: ((_ reason: Int) -> Void)?
    var onError: ((_ code: Int, _ message: String) -> Void)?
    /// 麦位音量回调(每秒一次)。驱动麦位光圈。
    var onVolumeChanged: ((_ userId: String, _ volume: Int) -> Void)?
    /// 跨房 PK 连麦结果。`code == 0` 表示成功。
    var onOtherRoomConnected: ((_ userId: String, _ code: Int, _ message: String) -> Void)?

    private override init() { super.init() }

    // MARK: - 初始化

    func initialize() {
        guard AppConfig.tencentSDKAppID > 0 else {
            Log.warn("TRTC 未配置 SDKAppID,直播能力降级(请在 Configs/*.xcconfig 里填 TencentSDKAppID)")
            return
        }
        #if canImport(TXLiteAVSDK_TRTC)
        TRTCCloud.sharedInstance().delegate = self
        Log.liveLog("TRTC 初始化完成 sdkAppId=\(AppConfig.tencentSDKAppID)")
        #else
        Log.warn("TRTC SDK 未安装,需执行 `pod install`")
        #endif
    }

    // MARK: - 进房 / 退房

    /// 观众进房。`userSig` 必须来自服务端(`obtainUsersig`)。
    func enterRoom(_ roomId: String, userId: String, userSig: String, role: Role) {
        #if canImport(TXLiteAVSDK_TRTC)
        guard AppConfig.tencentSDKAppID > 0 else {
            onError?(-1, "未配置腾讯云 SDKAppID")
            return
        }

        let params = TRTCParams()
        // TRTCParams.sdkAppId 是 UInt32,而配置里读出来是 Int32 —— 必须显式转换
        params.sdkAppId = UInt32(AppConfig.tencentSDKAppID)
        params.userId = userId
        params.userSig = userSig
        params.strRoomId = Self.roomIdPrefix + roomId
        params.role = (role == .anchor) ? TRTCRoleType.anchor : TRTCRoleType.audience

        // P0 只做视频直播场景。语音房(经 9 麦)在 P2 用 `.voiceChatRoom`。
        TRTCCloud.sharedInstance().enterRoom(params, appScene: .LIVE)

        // 开启音量评估:每 1000ms 回调一次,用于麦位光圈动画。
        // 对应 Android `enableAudioVolumeEvaluation(1000, true)`。
        TRTCCloud.sharedInstance().enableAudioVolumeEvaluation(1000)
        currentRoomId = roomId
        Log.liveLog("进入房间 \(roomId) role=\(role) streamRoomId=\(params.strRoomId)")
        #else
        Log.warn("TRTC SDK 未安装,跳过 enterRoom")
        #endif
    }

    func exitRoom() {
        #if canImport(TXLiteAVSDK_TRTC)
        TRTCCloud.sharedInstance().exitRoom()
        #endif
        isInRoom = false
        currentRoomId = nil
    }

    // MARK: - 画面

    /// 主播本地预览。
    func startLocalPreview(in view: UIView, frontCamera: Bool = true) {
        #if canImport(TXLiteAVSDK_TRTC)
        TRTCCloud.sharedInstance().startLocalPreview(frontCamera, view: view)
        #endif
    }

    func stopLocalPreview() {
        #if canImport(TXLiteAVSDK_TRTC)
        TRTCCloud.sharedInstance().stopLocalPreview()
        #endif
    }

    /// 拉取远端画面。
    func startRemoteView(userId: String, in view: UIView) {
        #if canImport(TXLiteAVSDK_TRTC)
        TRTCCloud.sharedInstance().startRemoteView(userId, streamType: .big, view: view)
        #endif
    }

    func stopRemoteView(userId: String) {
        #if canImport(TXLiteAVSDK_TRTC)
        TRTCCloud.sharedInstance().stopRemoteView(userId, streamType: .big)
        #endif
    }

    // MARK: - 音频

    func startLocalAudio() {
        #if canImport(TXLiteAVSDK_TRTC)
        TRTCCloud.sharedInstance().startLocalAudio(.speech)
        #endif
    }

    func stopLocalAudio() {
        #if canImport(TXLiteAVSDK_TRTC)
        TRTCCloud.sharedInstance().stopLocalAudio()
        #endif
    }

    func muteAllRemoteAudio(_ muted: Bool) {
        #if canImport(TXLiteAVSDK_TRTC)
        TRTCCloud.sharedInstance().muteAllRemoteAudio(muted)
        #endif
    }

    // MARK: - 背景音乐(BGM)

    /// 播放背景音乐。对应安卓 `TRTCAudioManagerUtils.startMusic`.
    /// - Parameters:
    ///   - url: 音乐地址(后端 `musicUrl`,TRTC 支持直接传网络 URL)
    ///   - publish: 是否混音后推给远端。主播/房间音乐应传 true,观众端只本地播放。
    ///   - id: 音乐 ID,多次切歌必须复用同一个 ID。
    func startBGM(url: String,
                  loopCount: Int = 1000,
                  publish: Bool = true,
                  id: Int32 = 60) {
        #if canImport(TXLiteAVSDK_TRTC)
        let param = TXAudioMusicParam()
        param.id = id
        param.path = url
        param.loopCount = loopCount
        param.publish = publish
        let manager = TRTCCloud.sharedInstance().getAudioEffectManager()
        manager.startPlayMusic(param,
                               onStart: { _ in },
                               onProgress: { _, _ in },
                               onComplete: { _ in })
        Log.liveLog("BGM 播放 id=\(id) publish=\(publish) url=\(url)")
        #else
        Log.warn("TRTC 未安装,跳过 BGM 播放")
        #endif
    }

    func stopBGM(id: Int32 = 60) {
        #if canImport(TXLiteAVSDK_TRTC)
        TRTCCloud.sharedInstance().getAudioEffectManager().stopPlayMusic(id)
        #endif
    }

    func pauseBGM(id: Int32 = 60) {
        #if canImport(TXLiteAVSDK_TRTC)
        TRTCCloud.sharedInstance().getAudioEffectManager().pausePlayMusic(id)
        #endif
    }

    func resumeBGM(id: Int32 = 60) {
        #if canImport(TXLiteAVSDK_TRTC)
        TRTCCloud.sharedInstance().getAudioEffectManager().resumePlayMusic(id)
        #endif
    }

    /// 设置 BGM 的本地播放与远端混音音量(0~100)。
    func setBGMVolume(id: Int32 = 60, playout: Int = 60, publish: Int = 60) {
        #if canImport(TXLiteAVSDK_TRTC)
        let manager = TRTCCloud.sharedInstance().getAudioEffectManager()
        manager.setMusicPlayoutVolume(id, volume: playout)
        manager.setMusicPublishVolume(id, volume: publish)
        #endif
    }

    // MARK: - 跨房 PK

    /// 连麦对方房间(跨房 PK)。
    ///
    /// 对应 Android `PKVideoLayout` 里的 `ConnectOtherRoom`。
    ///
    /// 参数是一段 JSON 字符串,这是 TRTC iOS 的接口约定:
    /// ```json
    /// { "strRoomId": "hzyy123", "userId": "对方主播ID" }
    /// ```
    /// 因为我们全程用**字符串房间号**(`"hzyy" + roomId`),
    /// 所以必须传 `strRoomId` 而不是数字的 `roomId`,否则 TRTC 会当成两个不同的房间。
    ///
    /// ⚠️ 这段只能在真机上验证:模拟器没有摄像头与音频采集,
    /// 跨房连麦的成功率与延时都测不出来。
    func connectOtherRoom(otherRoomId: String, hostUserId: String) {
        #if canImport(TXLiteAVSDK_TRTC)
        let payload: [String: Any] = [
            "strRoomId": Self.roomIdPrefix + otherRoomId,
            "userId": hostUserId
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else {
            Log.error("跨房 PK 参数序列化失败")
            return
        }

        TRTCCloud.sharedInstance().connectOtherRoom(json)
        Log.liveLog("请求跨房连麦 → \(payload)")

        #else
        Log.warn("TRTC 未安装,跳过跨房连麦")
        onOtherRoomConnected?(hostUserId, -1, "TRTC 未安装")
        #endif
    }

    /// 断开跨房 PK。
    func disconnectOtherRoom() {
        #if canImport(TXLiteAVSDK_TRTC)
        TRTCCloud.sharedInstance().disconnectOtherRoom()
        #endif
        Log.liveLog("断开跨房连麦")
    }

    // MARK: - 类型

    enum Role: String {
        case audience
        case anchor
    }
}

// MARK: - TRTCCloudDelegate

#if canImport(TXLiteAVSDK_TRTC)
extension LiveService: TRTCCloudDelegate {

    func onEnterRoom(_ result: Int) {
        isInRoom = result > 0
        Log.liveLog("onEnterRoom result=\(result)")
        onEnterRoom?(result)
    }

    func onExitRoom(_ reason: Int) {
        isInRoom = false
        Log.liveLog("onExitRoom reason=\(reason)")
        onExitRoom?(reason)
    }

    func onUserVideoAvailable(_ userId: String, available: Bool) {
        Log.liveLog("onUserVideoAvailable user=\(userId) available=\(available)")
        onRemoteVideoAvailable?(userId, available)
    }

    func onUserVoiceVolume(_ userVolumes: [TRTCVolumeInfo]?, totalVolume: Int) {
        guard let userVolumes else { return }
        for info in userVolumes {
            guard let userId = info.userId, !userId.isEmpty else { continue }
            onVolumeChanged?(userId, Int(info.volume))
        }
    }

    func onConnectOtherRoom(_ userId: String, errCode code: Int, errMsg: String) {
        Log.liveLog("onConnectOtherRoom user=\(userId) code=\(code) msg=\(errMsg)")
        onOtherRoomConnected?(userId, code, errMsg)
    }

    func onError(_ errCode: Int, errMsg: String?, extInfo: [AnyHashable: Any]?) {
        Log.error("TRTC error \(errCode): \(errMsg ?? "")")
        onError?(errCode, errMsg ?? "直播开小差了")
    }
}
#endif
