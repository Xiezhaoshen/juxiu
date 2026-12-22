import Foundation

/// 环境装配:在这里统一完成「一次性」初始化。
///
/// 顺序有讲究:
/// 1. 日志 / 崩溃上报先起(后续任何失败都能留下痕迹)
/// 2. IM 先于 TRTC(房间依赖 IM 的群 ID 与信令通道,Android 端同序)
/// 3. 最后才是业务层缓存预热
enum AppEnvironment {

    static func bootstrap() {
        Log.lifecycle("启动 \(AppConfig.displayName) v\(AppConfig.version)(\(AppConfig.build)) env=\(AppConfig.environment.rawValue)")

        if AppConfig.isDebugLoggingEnabled {
            Log.verboseEnabled = true
        }

        IMService.shared.initialize()
        LiveService.shared.initialize()

        // P0 阶段:恢复上次登录态。真正的静默登录在 P1 接 `/user/login`。
        AuthManager.shared.restoreSession()

        // 私信走腾讯 IM 的会话/消息监听。先注册监听并补一次 IM 登录,
        // 这样冷启动恢复登录态后也能收到私信和未读数变化。
        ChatService.shared.start()

        // 能力开关:先用本地缓存立即可用,再后台刷新。
        // 断网或后端未部署时不会阻塞启动,也不会退化成「全开」。
        Task {
            await ClientConfigService.shared.refreshIfNeeded()
        }
    }
}
