import Foundation

/// 提现/银行卡接口。
///
/// 大部分路径来自安卓 `BaseRequestApi` 与后端 `RestUserAccountBankController`:
/// - `user/userAccount/myAccount` 绑定状态与余额
/// - `user/userAccountBank/*` 多张银行卡的查询/新增/编辑/解绑
/// - `user/userAccount/bindUserAccount` 绑定支付宝(后端仍要求短信验证码)
/// - `user/userWithdraw/applyWithdraw` / `withdrawList` 提现与记录
///
/// 这里用放在 feature 目录里的 API 分组,而不是改公共 `Endpoints.swift`,
/// 方便和另一个并行进程同时开发,减少合并冲突。
extension API {
    enum Withdraw {
        static let account = "user/userAccount/myAccount"
        static let bankList = "user/userAccountBank/bankList"
        static let bindBank = "user/userAccountBank/bindBank"
        static let editBank = "user/userAccountBank/editBank"
        static let deleteBank = "user/userAccountBank/deleteBatch"
        static let bindAlipay = "user/userAccount/bindUserAccount"
    }
}

enum WithdrawService {

    // MARK: - 账户与配置

    static func loadAccount() async throws -> WithdrawAccount {
        let raw = try await APIClient.shared.request(
            Endpoint(path: API.Withdraw.account, method: .get),
            as: JSONObject.self
        )
        return WithdrawAccount(raw)
    }

    /// 当前登录用户的手机号(支付宝绑定要发验证码)。优先用登录态里的资料,
    /// 冷启动后登录态可能只有 token,再查一次 `myUserCenter`。
    static func loadMobile() async -> String? {
        if let mobile = AuthManager.shared.currentUser?.mobile, !mobile.isEmpty {
            return mobile
        }
        do {
            let raw = try await APIClient.shared.request(
                Endpoint(path: API.Account.userCenter, method: .get),
                as: JSONObject.self
            )
            return ProfileSnapshot(raw).mobile
        } catch {
            Log.warn("读取手机号失败:\((error as? LocalizedError)?.errorDescription ?? "")")
            return nil
        }
    }

    /// 读取提现比例、最低金额、换算比例、提现说明。
    ///
    /// 后端是四个独立的 `config/queryConfig` 配置,任何一个失败都不应阻止
    /// 用户进提现页(最终金额以后端 applyWithdraw 的校验为准),所以这里全部用
    /// `try?` 降级。
    static func loadConfig() async -> WithdrawConfig {
        async let ratio = configValue(group: "userWithdraw", name: "withdrawRatio")
        async let minMoney = configValue(group: "userWithdraw", name: "minMoney")
        async let rule = configValue(group: "userWithdraw", name: "withdrawalRule")
        async let rate = configValue(group: "moneyConvert", name: "moneyToDiamond")

        let values = await (ratio, minMoney, rule, rate)
        return WithdrawConfig(
            withdrawRatio: values.0.flatMap { Double($0) },
            minMoney: values.1.flatMap { Double($0) },
            diamondsPerYuan: values.3.flatMap { Double($0) },
            ruleURL: values.2
        )
    }

    private static func configValue(group: String, name: String) async -> String? {
        do {
            let raw = try await APIClient.shared.request(
                Endpoint(
                    path: API.Config.query,
                    method: .get,
                    parameters: Endpoint.params(
                        ("configGroup", group),
                        ("configName", name)
                    )
                ),
                as: JSONObject.self
            )
            return raw.string("configValue")
        } catch {
            Log.warn("读取配置 \(group)/\(name) 失败:\((error as? LocalizedError)?.errorDescription ?? "")")
            return nil
        }
    }

    // MARK: - 银行卡

    static func loadBankCards() async throws -> [BankCard] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Withdraw.bankList, method: .get),
            as: JSONArrayPayload.self
        )
        return payload.items.map(BankCard.init)
    }

    static func addBankCard(_ card: BankCard) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Withdraw.bindBank,
                parameters: Endpoint.params(
                    ("cardRealName", card.cardRealName),
                    ("cardBankName", card.cardBankName),
                    ("cardBankNo", card.cardBankNo),
                    ("cardBankOpening", card.cardBankOpening)
                )
            )
        )
    }

    static func updateBankCard(_ card: BankCard) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Withdraw.editBank,
                parameters: Endpoint.params(
                    ("id", card.id),
                    ("userId", card.userId),
                    ("createTime", card.createTime),
                    ("cardRealName", card.cardRealName),
                    ("cardBankName", card.cardBankName),
                    ("cardBankNo", card.cardBankNo),
                    ("cardBankOpening", card.cardBankOpening)
                )
            )
        )
    }

    static func deleteBankCard(id: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Withdraw.deleteBank,
                parameters: Endpoint.params(("ids", id))
            )
        )
    }

    // MARK: - 支付宝绑定

    static func bindAlipay(mobile: String,
                           accountName: String,
                           aliAccountNo: String,
                           captcha: String) async throws {
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.Withdraw.bindAlipay,
                parameters: Endpoint.params(
                    ("mobile", mobile),
                    ("event", "verifyPhone"),
                    ("captcha", captcha),
                    ("type", "1"),
                    ("accountName", accountName),
                    ("aliAccountNo", aliAccountNo)
                )
            )
        )
    }

    // MARK: - 提现

    static func applyWithdraw(method: WithdrawMethod,
                              diamonds: Double,
                              bankId: String?) async throws {
        var params: [String: String] = [
            "type": String(method.rawValue),
            "integralNum": WithdrawFormatter.diamonds(diamonds)
        ]
        if method == .bank {
            params["bankId"] = bankId
        }
        try await APIClient.shared.requestVoid(
            Endpoint(path: API.Wallet.applyWithdraw, parameters: params)
        )
    }

    static func loadRecords(page: Int,
                            pageSize: Int = 20,
                            dateTime: String? = nil) async throws -> (items: [WithdrawRecord], total: Int) {
        let result = try await APIClient.shared.request(
            Endpoint(
                path: API.Wallet.withdrawList,
                parameters: Endpoint.params(
                    ("pageNum", page),
                    ("pageSize", pageSize),
                    ("dateTime", dateTime)
                )
            ),
            as: PageResult<JSONObject>.self
        )
        return (result.items.map(WithdrawRecord.init), result.count)
    }
}
