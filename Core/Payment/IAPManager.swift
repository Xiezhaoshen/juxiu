import Foundation
import StoreKit

/// iOS 内购。
///
/// **这是 iOS 版能否成立的关键模块。**
/// Android 端用支付宝 / 微信 App 支付,但在 iOS 上售卖虚拟币、礼物、爵位、装扮
/// 属于「数字商品」,按 App Store 3.1.1 必须走 IAP,苹果抽成 30%。
/// 现有后端 `zb_user_recharge.payment_type` 已预留 `4 = 苹果内购`,
/// `zb_user_recharge_menu` 也有独立的 `ios_price` 列,说明链路本来就是按双端设计的。
///
/// 实现基于 **StoreKit 2**(iOS 15+),比 `SKPaymentQueue` 简洁且自带事务验证。
@available(iOS 15.0, *)
final class IAPManager {

    static let shared = IAPManager()

    struct PurchaseResult {
        let productId: String
        /// StoreKit 2 的 JWS 签名收据。
        let jws: String
        /// 兼容旧版 verifyReceipt 接口的 base64 收据(可能为空)。
        let legacyReceipt: String?
        let transactionId: String
        let purchaseDate: Date
        /// 是否为恢复购买(非本次新购)
        let restored: Bool
    }

    enum IAPError: LocalizedError {
        case productNotFound(String)
        case verificationFailed
        case userCancelled
        case pending
        case notConfigured
        case backend(String)

        var errorDescription: String? {
            switch self {
            case let .productNotFound(id): return "商品不存在:\(id)"
            case .verificationFailed: return "交易校验失败,请联系客服"
            case .userCancelled: return "已取消支付"
            case .pending: return "支付待处理,请稍后在「我的订单」查看"
            case .notConfigured: return "内购未配置"
            case let .backend(message): return message
            }
        }
    }

    private var products: [String: Product] = [:]

    private init() {}

    // MARK: - 商品

    /// 拉取商品信息。`productIds` 来自后端 `recharge/queryRechargeMenu` 返回的 `productId`。
    func loadProducts(productIds: [String]) async throws -> [Product] {
        guard !productIds.isEmpty else { return [] }

        let fetched = try await Product.products(for: productIds)
        var map: [String: Product] = [:]
        for product in fetched {
            map[product.id] = product
        }
        products = map

        Log.net("IAP 拉取到 \(fetched.count)/\(productIds.count) 个商品")
        return fetched
    }

    func product(for id: String) -> Product? { products[id] }

    // MARK: - 购买

    func purchase(productId: String) async throws -> PurchaseResult {
        let product: Product
        if let cached = products[productId] {
            product = cached
        } else if let fetched = try? await Product.products(for: [productId]).first {
            products[productId] = fetched
            product = fetched
        } else {
            throw IAPError.productNotFound(productId)
        }

        let result = try await product.purchase()

        switch result {
        case let .success(verification):
            let transaction = try checkVerified(verification)
            await transaction.finish()

            return PurchaseResult(
                productId: productId,
                jws: verification.jwsRepresentation,
                legacyReceipt: Self.readLegacyReceipt(),
                transactionId: String(transaction.id),
                purchaseDate: transaction.purchaseDate,
                restored: false
            )

        case .userCancelled:
            throw IAPError.userCancelled

        case .pending:
            throw IAPError.pending

        @unknown default:
            throw IAPError.verificationFailed
        }
    }

    // MARK: - 恢复购买

    func restore() async throws -> [PurchaseResult] {
        var results: [PurchaseResult] = []

        for await result in Transaction.currentEntitlements {
            guard case let .verified(transaction) = result else { continue }
            results.append(PurchaseResult(
                productId: transaction.productID,
                jws: result.jwsRepresentation,
                legacyReceipt: Self.readLegacyReceipt(),
                transactionId: String(transaction.id),
                purchaseDate: transaction.purchaseDate,
                restored: true
            ))
        }

        Log.net("IAP 恢复 \(results.count) 笔交易")
        return results
    }

    /// 监听「Ask to Buy」批准、订阅续订、退款撤销等事务更新。
    /// 必须在 App 启动时调用,否则会漏掉在 App 外完成的交易。
    func startObservingTransactions(onUpdate: @escaping (PurchaseResult) -> Void) {
        Task.detached {
            for await result in Transaction.updates {
                guard case let .verified(transaction) = result else {
                    Log.error("IAP 收到未通过校验的事务")
                    continue
                }
                let payload = PurchaseResult(
                    productId: transaction.productID,
                    jws: result.jwsRepresentation,
                    legacyReceipt: Self.readLegacyReceipt(),
                    transactionId: String(transaction.id),
                    purchaseDate: transaction.purchaseDate,
                    restored: true
                )
                await transaction.finish()
                Log.net("IAP 事务更新 \(transaction.productID) id=\(transaction.id)")
                onUpdate(payload)
            }
        }
    }

    // MARK: - 校验

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case let .unverified(_, error):
            Log.error("IAP 校验失败:\(error.localizedDescription)")
            throw IAPError.verificationFailed
        case let .verified(payload):
            return payload
        }
    }

    /// 旧版收据(用于兼容后端现有的 `verifyReceipt` 校验方式)。
    /// 后端升级到 App Store Server API v2 后可移除。
    private static func readLegacyReceipt() -> String? {
        guard let url = Bundle.main.appStoreReceiptURL,
              let data = try? Data(contentsOf: url) else { return nil }
        return data.base64EncodedString()
    }
}
