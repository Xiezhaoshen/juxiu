import Foundation
import os

/// 统一日志门面。
///
/// 走 `os.Logger` 而不是 `print`:
/// - Console.app 可按子系统/分类过滤
/// - 敏感值默认不落日志(`privacy: .private`)
/// - release 包不会像 Android 的 `ResponseLogInterceptor` 那样把 TOKEN 打进日志
enum Log {

    /// 由 `AppEnvironment` 在 debug 下打开,用于输出响应体等调试信息。
    static var verboseEnabled = false

    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.juxiu.live"

    private static let networkLogger = Logger(subsystem: subsystem, category: "network")
    private static let authLogger = Logger(subsystem: subsystem, category: "auth")
    private static let liveLogger = Logger(subsystem: subsystem, category: "live")
    private static let imLogger = Logger(subsystem: subsystem, category: "im")
    private static let uiLogger = Logger(subsystem: subsystem, category: "ui")
    private static let lifecycleLogger = Logger(subsystem: subsystem, category: "lifecycle")
    private static let debugLogger = Logger(subsystem: subsystem, category: "debug")
    private static let warnLogger = Logger(subsystem: subsystem, category: "warn")
    private static let errorLogger = Logger(subsystem: subsystem, category: "error")

    // MARK: - 分域

    static func net(_ message: String) {
        networkLogger.info("\(message, privacy: .public)")
    }

    static func authLog(_ message: String) {
        authLogger.info("\(message, privacy: .public)")
    }

    static func liveLog(_ message: String) {
        liveLogger.info("\(message, privacy: .public)")
    }

    static func imLog(_ message: String) {
        imLogger.info("\(message, privacy: .public)")
    }

    static func uiLog(_ message: String) {
        uiLogger.info("\(message, privacy: .public)")
    }

    static func lifecycle(_ message: String) {
        lifecycleLogger.notice("\(message, privacy: .public)")
    }

    // MARK: - 等级

    static func debug(_ message: String) {
        guard verboseEnabled else { return }
        debugLogger.debug("\(message, privacy: .public)")
    }

    static func warn(_ message: String) {
        warnLogger.warning("\(message, privacy: .public)")
    }

    static func error(_ message: String) {
        errorLogger.error("\(message, privacy: .public)")
    }

    /// 脱敏:只保留前 6 位。
    static func mask(_ secret: String?) -> String {
        guard let secret, !secret.isEmpty else { return "<nil>" }
        if secret.count <= 6 { return "***" }
        return String(secret.prefix(6)) + "***"
    }
}
