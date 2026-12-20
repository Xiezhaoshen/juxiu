import Foundation
import UIKit
import AuthenticationServices
import CryptoKit
import Security

/// Sign in with Apple。
///
/// **为什么必须有**:一旦 App 提供了微信 / QQ 等第三方登录,
/// App Store 规则 4.8 就要求同时提供 Sign in with Apple,否则直接拒审。
/// 这是本次重写里**成本最低但最容易漏掉**的合规项。
///
/// 服务端需要校验的东西(已在 P3 清单里):
/// - `identityToken` 的签名(取 Apple 公钥,`https://appleid.apple.com/auth/keys`)
/// - `iss == https://appleid.apple.com`
/// - `aud == bundle id`
/// - `nonce` 与客户端提交的一致
/// - `exp` 未过期
///
/// 客户端这里只负责拿到凭据并交给后端,不做任何本地信任判断。
final class AppleSignInManager: NSObject {

    static let shared = AppleSignInManager()

    struct Credential {
        /// Apple 用户唯一标识(`ASAuthorizationAppleIDCredential.user`),
        /// 同一个 Apple ID 在同一个 App 下始终不变,可直接作为 `openId`。
        let userIdentifier: String
        /// JWT,交给后端验签
        let identityToken: String
        /// 授权码,可用于换取 refresh token(服务端撤销授权时需要)
        let authorizationCode: String?
        let fullName: PersonNameComponents?
        let email: String?
        /// 原始 nonce(未哈希),后端要拿它和 identityToken 里的 nonce 比对
        let nonce: String
    }

    enum AppleSignInError: LocalizedError {
        case cancelled
        case failed(String)
        case noCredential
        case presentationAnchorUnavailable

        var errorDescription: String? {
            switch self {
            case .cancelled: return "已取消授权"
            case let .failed(message): return "Apple 登录失败:\(message)"
            case .noCredential: return "未获取到 Apple 登录凭据"
            case .presentationAnchorUnavailable: return "无法弹出授权窗口"
            }
        }
    }

    private var continuation: CheckedContinuation<Credential, Error>?
    private var currentNonce: String?

    private override init() { super.init() }

    // MARK: - 入口

    @MainActor
    func signIn() async throws -> Credential {
        let nonce = Self.randomNonce()
        currentNonce = nonce

        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        // Apple 要求传 nonce 的 SHA256,防止重放
        request.nonce = Self.sha256(nonce)

        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self

        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Credential, Error>) in
            self.continuation = continuation
            controller.performRequests()
        }
    }

    // MARK: - Nonce

    private static func randomNonce(length: Int = 32) -> String {
        precondition(length > 0)
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remaining = length

        while remaining > 0 {
            var random: UInt8 = 0
            let status = SecRandomCopyBytes(kSecRandomDefault, 1, &random)
            if status != errSecSuccess {
                continue
            }
            if random < charset.count {
                result.append(charset[Int(random)])
                remaining -= 1
            }
        }
        return result
    }

    private static func sha256(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func finish(_ result: Result<Credential, Error>) {
        let continuation = self.continuation
        self.continuation = nil
        currentNonce = nil
        continuation?.resume(with: result)
    }
}

// MARK: - ASAuthorizationControllerDelegate

extension AppleSignInManager: ASAuthorizationControllerDelegate {

    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            finish(.failure(AppleSignInError.noCredential))
            return
        }

        guard let tokenData = credential.identityToken,
              let identityToken = String(data: tokenData, encoding: .utf8) else {
            finish(.failure(AppleSignInError.noCredential))
            return
        }

        let code = credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }

        let payload = Credential(
            userIdentifier: credential.user,
            identityToken: identityToken,
            authorizationCode: code,
            fullName: credential.fullName,
            email: credential.email,
            nonce: currentNonce ?? ""
        )

        Log.authLog("Apple 授权成功 user=\(Log.mask(credential.user))")
        finish(.success(payload))
    }

    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithError error: Error) {
        if let authError = error as? ASAuthorizationError, authError.code == .canceled {
            finish(.failure(AppleSignInError.cancelled))
            return
        }
        finish(.failure(AppleSignInError.failed(error.localizedDescription)))
    }
}

// MARK: - ASAuthorizationControllerPresentationContextProviding

extension AppleSignInManager: ASAuthorizationControllerPresentationContextProviding {

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
        let window = scenes
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
        return window ?? ASPresentationAnchor()
    }
}
