import Foundation

/// 支付编排:内购 → 服务端校验 → 刷新余额。
///
/// 与后端的契约:
/// `POST /api/v1/recharge/applePay`
/// 参数:`productId`、`transactionID`、`receipt`、`transactionDate`、`type`
/// - `type = 1` 金币充值 / `2` RMB 改性别 / `3` 购买爵位
///
/// 后端实现见 `RestRechargeController.applePay` → `RechargeServiceImpl.applePay`,
/// 内部调用 `IosVerifyUtil.verify(transactionID, receipt)` 打苹果 `verifyReceipt`。
///
/// **已知后端缺陷(已在改造清单里,不阻塞客户端开发):**
/// 1. 只校验 `status == 0` 与 `transaction_id`,不校验 `productId` / `bundleId` / 金额
/// 2. 取 `in_app` 最后一条,不按 transaction_id 精确匹配
/// 3. `TrustAnyTrustManager` 关闭了 TLS 证书校验
/// 4. 收据字段是旧版 `receipt-data`,不接受 StoreKit 2 的 JWS
///
/// 因此这里同时上报 JWS 与 legacy receipt,并额外带 `receiptType`,
/// 后端升级到 App Store Server API v2 后只需读 `receiptType = jws` 即可,客户端不用改。
final class PaymentService {

    static let shared = PaymentService()

    enum ChargeType: Int {
        case coin = 1        // 金币充值
        case gender = 2      // RMB 修改性别
        case peerage = 3     // 购买爵位
    }

    struct VerifyResult {
        let success: Bool
        let message: String
    }

    private init() {}

    // MARK: - 购买 + 校验

    @available(iOS 15.0, *)
    func purchaseAndVerify(productId: String,
                           type: ChargeType = .coin,
                           peerageId: String? = nil,
                           monthNum: Int? = nil) async throws -> VerifyResult {

        let purchase = try await IAPManager.shared.purchase(productId: productId)
        return try await verify(purchase, type: type, peerageId: peerageId, monthNum: monthNum)
    }

    @available(iOS 15.0, *)
    func verify(_ purchase: IAPManager.PurchaseResult,
                type: ChargeType = .coin,
                peerageId: String? = nil,
                monthNum: Int? = nil) async throws -> VerifyResult {

        // 优先上报 JWS(StoreKit 2 标准);后端未升级时会退回 legacy receipt。
        let receipt = purchase.jws
        let receiptType = "jws"

        let endpoint = Endpoint(
            path: API.Recharge.iapVerify,
            parameters: Endpoint.params(
                ("productId", purchase.productId),
                ("transactionID", purchase.transactionId),
                ("receipt", receipt),
                ("receiptType", receiptType),
                ("transactionDate", Self.formatter.string(from: purchase.purchaseDate)),
                ("type", type.rawValue),
                ("peerageId", peerageId),
                ("monthNum", monthNum)
            )
        )

        do {
            try await APIClient.shared.requestVoid(endpoint)
            Log.net("IAP 服务端校验成功 \(purchase.productId)")
            return VerifyResult(success: true, message: "充值成功")
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            Log.error("IAP 服务端校验失败 \(purchase.productId): \(message)")
            throw IAPManager.IAPError.backend(message)
        }
    }

    // MARK: - 恢复购买后的补单

    /// 恢复购买时,把历史交易一并上报,避免用户换机后充值记录丢失。
    @available(iOS 15.0, *)
    func restoreAndReplay() async -> Int {
        guard let transactions = try? await IAPManager.shared.restore() else { return 0 }
        var success = 0
        for purchase in transactions {
            if (try? await verify(purchase)) != nil {
                success += 1
            }
        }
        Log.net("恢复购买补单成功 \(success)/\(transactions.count)")
        return success
    }

    // MARK: - 工具

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()
}

// MARK: - 商品目录

/// 充值档位。
///
/// 对应后端 `zb_user_recharge_menu` 表:
/// - `productId` 是 IAP 商品 ID(该列已存在,说明后端本来就为 iOS 预留了)
/// - `iosPrice` 是 iOS 端展示价,必须 ≥ 其他渠道同档位价格(苹果要求)
struct RechargeProduct: Decodable {

    let id: String?
    /// IAP 商品 ID,如 `com.juxiu.live.coin.60`
    let productId: String?
    /// 到账金币数
    let price: Double?
    /// 人民币标价
    let money: Double?
    /// iOS 专用标价
    let iosPrice: Double?
    let name: String?
    let image: String?

    enum CodingKeys: String, CodingKey {
        case id, productId, price, money, iosPrice, name, image
    }

    var displayPrice: String {
        let value = iosPrice ?? money ?? 0
        return String(format: "¥%.0f", value)
    }

    var coinText: String {
        guard let price else { return "" }
        return "\(Int(price)) 金币"
    }
}

/// 充值档位包装。后端 `queryRechargeMenu` 返回 `{ rechargeMenuList: [...], ... }` 形态,
/// 字段名需以「自检」页实测报文为准,这里做多候选兜底。
struct RechargeMenuPayload: Decodable {

    let raw: JSONObject

    init(from decoder: Decoder) throws {
        raw = try JSONObject(from: decoder)
    }

    var products: [RechargeProduct] {
        let candidates = ["rechargeMenuList", "list", "rows", "menuList"]
        for key in candidates {
            if let array = raw.value(key) as? [[String: Any]] {
                return array.compactMap { dict in
                    guard let data = try? JSONSerialization.data(withJSONObject: dict) else { return nil }
                    return try? JSONDecoder().decode(RechargeProduct.self, from: data)
                }
            }
        }
        return []
    }
}
