import Foundation
import Security

/// 本地凭据存储。
///
/// Android 端把 token 放在 `SharedPreferences` 明文里(`SPStaticUtils.put("MY_TOKEN")`),
/// 设备被 root 或备份导出即可读走。iOS 端统一放 Keychain,并设置
/// `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`,既支持后台推送时的读取,
/// 又不会随 iCloud 备份迁移到其他设备。
final class TokenStore {

    static let shared = TokenStore()

    private let service = "com.juxiu.live.auth"
    private let tokenKey = "access_token"
    private let userIdKey = "user_id"
    private let userSigKey = "im_user_sig"
    private let userSigExpireKey = "im_user_sig_expire"

    private init() {}

    // MARK: - Token

    var token: String? {
        get { read(tokenKey) }
        set {
            if let newValue, !newValue.isEmpty {
                write(newValue, for: tokenKey)
            } else {
                delete(tokenKey)
            }
        }
    }

    var userId: String? {
        get { read(userIdKey) }
        set {
            if let newValue {
                write(newValue, for: userIdKey)
            } else {
                delete(userIdKey)
            }
        }
    }

    // MARK: - IM UserSig

    /// 服务端签发的 IM userSig。
    /// 注意:**绝不能在客户端用 SECRETKEY 自行生成**。
    var imUserSig: String? {
        get {
            guard let sig = read(userSigKey), !isUserSigExpired else { return nil }
            return sig
        }
        set {
            if let newValue {
                write(newValue, for: userSigKey)
            } else {
                delete(userSigKey)
                delete(userSigExpireKey)
            }
        }
    }

    var userSigExpireAt: Date? {
        get {
            guard let raw = read(userSigExpireKey), let interval = Double(raw) else { return nil }
            return Date(timeIntervalSince1970: interval)
        }
        set {
            if let newValue {
                write(String(newValue.timeIntervalSince1970), for: userSigExpireKey)
            } else {
                delete(userSigExpireKey)
            }
        }
    }

    /// 提前 5 分钟判定过期,避免踩在边界上。
    var isUserSigExpired: Bool {
        guard let expireAt = userSigExpireAt else { return false }
        return expireAt.timeIntervalSinceNow < 300
    }

    // MARK: - 清理

    func clear() {
        [tokenKey, userIdKey, userSigKey, userSigExpireKey].forEach(delete)
    }

    // MARK: - Keychain 原语

    private func baseQuery(for key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
    }

    // MARK: - 调试覆盖

    /// 截图/调试模式下用内存值顶替 Keychain。
    ///
    /// 为什么需要:CI 里为了免配置签名,构建时 CODE_SIGNING_ALLOWED=NO,
    /// 模拟器没有 entitlement,Keychain 读写一律返回 -34018,
    /// 于是 App 永远处于「未登录」,截出来全是空态。
    /// 通过启动参数注入 token,才能截到登录后的真实界面。
    private static var debugOverrides: [String: String] = [:]

    static func applyDebugOverride(token: String?, userId: String?) {
        let store = shared
        if let token, !token.isEmpty {
            debugOverrides[store.tokenKey] = token
        }
        if let userId, !userId.isEmpty {
            debugOverrides[store.userIdKey] = userId
        }
        if !debugOverrides.isEmpty {
            Log.debug("TokenStore 已应用调试覆盖")
        }
    }

    private func read(_ key: String) -> String? {
        if let override = Self.debugOverrides[key] {
            return override
        }
        var query = baseQuery(for: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            if status != errSecItemNotFound {
                Log.error("Keychain 读取失败 \(key) status=\(status)")
            }
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    private func write(_ value: String, for key: String) {
        guard let data = value.data(using: .utf8) else { return }

        let query = baseQuery(for: key)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return }

        if updateStatus == errSecItemNotFound {
            var insert = query
            insert.merge(attributes) { _, new in new }
            let addStatus = SecItemAdd(insert as CFDictionary, nil)
            if addStatus != errSecSuccess {
                Log.error("Keychain 写入失败 \(key) status=\(addStatus)")
            }
        } else {
            Log.error("Keychain 更新失败 \(key) status=\(updateStatus)")
        }
    }

    private func delete(_ key: String) {
        let status = SecItemDelete(baseQuery(for: key) as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            Log.error("Keychain 删除失败 \(key) status=\(status)")
        }
    }
}
