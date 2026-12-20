import Foundation

/// 登录返回体。
///
/// 对应后端 `UserDetailsVO`:
/// ```json
/// { "code": 1, "data": { "userVo": { ... }, "token": "xxx" } }
/// ```
struct LoginResult: Decodable {
    let userVo: UserProfile?
    let token: String?

    var resolvedToken: String { token ?? "" }
}

/// 用户资料。
///
/// 对应后端 `UserVO`。字段全部为可选:
/// 后端不同接口返回的 `UserVO` 粒度不一致(`myUserCenter` 与 `directDetail` 里的主播信息
/// 字段数不同),强类型必选会让某一个接口直接解析失败。
struct UserProfile: Codable {

    let id: String?
    let userId: String?
    let nickname: String?
    let image: String?
    let mobile: String?
    let showId: String?
    /// 1 男 / 2 女
    let sex: Int?
    let signature: String?
    /// 年龄
    let age: Int?
    /// 财富等级
    let wealthId: String?
    /// 魅力等级
    let charmId: String?
    /// 爵位
    let peerageId: String?
    /// 金币余额
    let integralNum: Double?
    /// 钻石余额
    let diamondNum: Double?

    /// 腾讯 IM/TRTC 的 userSig,登录时一并返回(`createUserTokenMap` 里设定)。
    /// 这正是我们要的:**票据由服务端签发**,客户端不再持有 SECRETKEY。
    let userSig: String?

    var displayName: String {
        let name = nickname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "用户\(showId ?? "")" : name
    }
}
