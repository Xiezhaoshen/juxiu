# 后端 iOS 适配 · 精确改动清单

> 所有行号来自 `D:\mu\化州源码 (2)\化州源码 (2)\化州源码\后台源码` 的实测,不是估计。
> 每条都写明「现状代码 → 建议改动 → 为什么 → 影响面」,可以直接交给后端同学合并。

---

## 零、先纠正一个说法:8 处 `if(1==1)`,但只有 4 处是问题

我此前笼统说过「3 处资金短路」,逐条核对后发现不准确。实际情况:

| # | 文件 | 行 | 实际行为 | 判定 |
|---|---|---|---|---|
| 1 | `RechargeServiceImpl.java` | **248** | 公众号微信充值**直接调用 `completePayment` 发货**,下方真正的微信下单代码永不执行 | 🔴 **资金漏洞,必修** |
| 2 | `UserCallRecordServiceImpl.java` | **121** | 1v1 音视频通话计费**直接返回 true** | 🔴 **资金漏洞,必修** |
| 3 | `CosSampleVerUtil.java` | **62 / 126 / 185 / 244 / 316** | 文本/图片/视频内容审核**五个入口全部短路** | 🔴 **合规风险,必修** |
| 4 | `AliSmsUtils.check()` | ~**108** | 万能验证码 `475869` 直接通过 | 🔴 **账号接管,必修** |
| 5 | `UserCancelApplyServiceImpl.java` | **111** | 注销申请的「是否有未完成订单」校验跳过 | 🟡 轻微,可后置 |
| 6 | `TencentServiceImpl.java` | **453** | `sendAllDirectMsg` 循环发完全服消息后 `return`,后续代码是死代码 | 🟢 有效性正确,只是写法丑 |
| 7 | `COSClientUtils.java` | **72** | 视频封面用 URL 拼接 `?ci-process=snapshot` 代替耗时的媒体处理任务 | 🟢 **是有意优化,别动** |
| 8 | `RestUserController.java` | **286** | 靓号密码登录被关闭(`fail("密码登录功能暂不开放")`) | 🟢 **产品决策,别动** |

> 第 7、8 条如果被误当成「漏洞」改掉,反而会引入新问题:COS 封面会退回耗时的媒体处理任务;靓号登录会重新开放一条没有风控的入口。**删之前先确认语义。**

---

## 一、🔴 P0 必改(上线前不做,等于给黑产留门)

### 1.1 公众号充值免费发币

**文件**:`zhongben-service/src/main/java/com/zhongben/service/recharge/impl/RechargeServiceImpl.java` 第 248 行
**方法**:`tencentWxPay`

```java
// 现状
if(1 == 1){  //支付成功
    completePayment(...);   // ← 直接发货,没有调用微信下单/校验
    return ...;
}
// 下面真正的微信 JSAPI 下单与签名逻辑永不执行
```

**改为**:整段删除 `if(1 == 1){...}` 包装,恢复下方原逻辑(让 `return` 前的发货动作由微信支付回调触发)。

**为什么**:任何人调 `/api/v1/recharge/tencentWxPay` 传个金额就能拿到金币。这是本次审计里**最严重的资损点**。

**影响面**:公众号内充值。App 内微信支付走的是 `/recharge/wxPay` → `WxPayUtils.payApp`,不受影响。

---

### 1.2 1v1 通话不计费

**文件**:`zhongben-service/src/main/java/com/zhongben/service/user/impl/UserCallRecordServiceImpl.java` 第 121 行
**方法**:`enterRoom`

```java
// 现状
public boolean enterRoom(...) {
    if(1 == 1){
        return true;    // ← 直接放行,不扣费、不校验余额
    }
    ...
}
```

**改为**:删除短路,恢复余额校验与扣费逻辑。

**为什么**:1v1 通话是付费功能,现在完全免费。

---

### 1.3 内容审核五个入口全短路

**文件**:`zhongben-service/src/main/java/com/zhongben/third/utils/CosSampleVerUtil.java`
**行号**:62(`textVer`)、126(`imageVer`)、185(`imageVerAll`)、244(`videoVer`)、316(另一处)

```java
// 现状(五个方法都是这个形状)
public static ... textVer(...) {
    if(1 == 1){
        return ...;   // ← 直接返回「通过」
    }
    // 下面调用腾讯云 TMS / COS CI 的代码永不执行
}
```

**改为**:删除短路。审核能力的代码其实**已经写好了**,只是被关掉了。
配套:在 `zb_config` 里补齐 `cos` 分组的 `secretId` / `secretKey` / `bucketName` / `region`。

**为什么**:直播 + 动态 + 视频三条内容链路目前**完全没有事前审核**,只有事后举报。
iOS 上架后一旦出现违规内容,Apple 会直接下架(1.2 用户生成内容)。

---

### 1.4 万能验证码

**文件**:`zhongben-common/src/main/java/com/zhongben/common/util/AliSmsUtils.java`(或 `third/utils/`)
**方法**:`check(String mobile, String event, String captcha)` 约 108 行

```java
// 现状
public static int check(String mobile, String event, String captcha) {
    int num = 0;
    //万能验证码
    if ("475869".equals(captcha)) {
        return num;     // ← num = 0 表示校验通过
    }
    ...
}
```

**改为**:整段删除。

**为什么**:`475869` 对**所有手机号 + 所有 event** 都有效,而 `check` 被登录、找回密码、换绑手机、三方绑定全部调用。
这意味着任何知道这个常量的人都能接管任意账号。它比 1.1 更危险,因为不需要登录。

**注意**:改完后要确认测试流程不依赖它,否则联调会全线失败。

---

## 二、🟠 P1 必改(iOS 上线依赖)

### 2.1 IAP 收据校验形同虚设

**文件**:`zhongben-service/src/main/java/com/zhongben/third/utils/IosVerifyUtil.java`

现状问题(三条,任何一条都足以被绕过):

1. `TrustAnyTrustManager` + `TrustAnyHostnameVerifier` 全放行 —— 中间人可伪造 Apple 的响应
2. 只校验 `status == 0` 与 `transaction_id`,**不校验 `product_id` / `bundle_id` / 金额**
3. 取 `in_app` 数组的**最后一条**,不按 `transaction_id` 精确匹配

**改为(推荐)**:改用 **App Store Server API v2**
`GET https://api.storekit.itunes.apple.com/inApps/v1/transactions/{transactionId}`,
用 App Store Connect 的 p8 私钥签 ES256 JWT 鉴权。返回体自带签名链,不用本地校验证书。

**过渡方案**(后端没排期时):保留 `verifyReceipt`,但必须补三条校验:

```java
// 1. 精确匹配 transaction_id,而不是取最后一条
JSONArray inApp = receipt.getJSONArray("in_app");
JSONObject matched = null;
for (int i = 0; i < inApp.size(); i++) {
    JSONObject item = inApp.getJSONObject(i);
    if (transactionID.equals(item.getString("transaction_id"))) { matched = item; break; }
}
if (matched == null) throw new DataHandleException("交易不匹配");

// 2. 校验 product_id 与订单档位一致
if (!menu.getProductId().equals(matched.getString("product_id"))) {
    throw new DataHandleException("商品不匹配");
}

// 3. 校验 bundle_id(防止拿别的 App 的收据来兑)
if (!"com.juxiu.live".equals(receipt.getString("bundle_id"))) {
    throw new DataHandleException("bundle 不匹配");
}
```

并删除 `TrustAnyTrustManager` / `TrustAnyHostnameVerifier`,恢复默认 TLS。

**客户端的配合**:iOS 端已同时上报 `receipt`(StoreKit 2 的 JWS)与 `receiptType=jws`,
后端只需按 `receiptType` 分流即可,客户端不用改。

---

### 2.2 支付接口必须按 client 关闭

**文件**:`zhongben-web/zhongben-app/src/main/java/com/zhongben/app/controller/recharge/RestRechargeController.java`

`aliPay` / `wxPay` / `tencentWxPay` 三个方法开头统一加:

```java
// iOS 只允许 IAP。这是接口级拦截,不是靠客户端藏按钮 ——
// 藏按钮属于「掩盖功能」,接口不拦等于没拦。
if (Client.IOS.getValue().equals(client)) {
    return fail("iOS 端请使用 App Store 内购");
}
```

`client` 从 JWT 里取(`AppBaseController.getClient()`),不要从请求参数取 —— 参数可伪造。

**为什么**:App Store 3.1.1。客户端藏入口只能骗过截图审核,抓包就能发现,属于典型的高危拒审项。

---

### 2.3 删除 `isIosRacking` 审核包机制

**涉及 5 个文件**:

| 文件 | 改动 |
|---|---|
| `zhongben-mapper/.../user/xml/UserMapper.xml` | 删除形如 `AND zb_user.id IN ("1813756011221815298")` 的硬编码白名单 |
| `zhongben-mapper/.../user/UserMapper.java` | 删除对应的方法参数 |
| `zhongben-service/.../user/impl/UserServiceImpl.java` | 删除 `isIosRacking` 分支 |
| `zhongben-web/.../appVersion/RestVersionController.java` | 第 54 行 `setIsAndroidRacking(1)` 无条件置位一起删 |
| `zhongben-entity/.../vo/app/VersionVO.java` | 保留字段(客户端可能还在读),但服务端恒返回 0 |

**为什么**:这是「审核期给审核员看阉割版、上线后放开」的实现,构成 App Store 2.3.1(隐藏功能)与 3.1.1(规避内购)。
一旦被发现,不是拒审而是**封开发者账号**。

**替代方案**:已提供 `zb_client_config` 表(见 `sql/V2_ios_adaptation.sql`)。
注意两者的区别:
- `isIosRacking` = 同一版本**运行时**按用户隐藏功能 → 违规
- `zb_client_config` = **不同平台**提供不同能力(如 iOS 不提供概率玩法) → 合规,属于产品差异

---

## 三、🟡 P2 建议改

### 3.1 userSig 必须服务端签发

**现状**:Android 端 `GenerateTestUserSig.java` 硬编码 `SDKAPPID` 与 `SECRETKEY`,
并**在客户端本地用 HMAC-SHA256 计算 userSig**。反编译即可伪造任意 `userId` 进任意房间/私聊。

**后端**:`/api/v1/user/obtainUsersig` 接口**已经存在**(`RestUserController` 第 522 行),
返回 `{ userSig: "..." }`,并且登录时 `createUserTokenMap` 也会把 userSig 塞进 `userVo`。

**要做的**:确认该接口的 Redis 缓存 TTL 与签名有效期一致,并在返回体里补 `expireAt`。
iOS 端已按「服务端签发 + 本地缓存 + 提前 5 分钟过期」实现(`Core/Storage/TokenStore.swift`)。

**Android 端**:属于遗留缺陷,建议在下一个 Android 版本一并改掉,不然 iOS 修了也没用 —— 攻击者会从 Android 进来。

---

### 3.2 APNs 推送

**现状**:
- `TencentServiceImpl.sendAllMsg` 显式 `PushFlag=1`,即**关闭离线推送**
- `sendmsg` 没有 `OfflinePushInfo`
- `UniPushUtils` 密钥全空,是死代码
- `zb_user.cid` 只有一个字段,只能存极光 CID

**要做的**:
1. 建 `zb_user_device`(已在 SQL 里)
2. 后端接入 APNs Token-based 鉴权(p8 私钥 + ES256 JWT,与 IAP 复用同一套 p8)
3. `sendmsg` 补 `OfflinePushInfo`;`sendAllMsg` 的 `PushFlag` 改 0
4. 系统消息、公会审核结果、提现到账等业务消息在 insert 后异步推

**客户端**:`JournalService` 里已预留 `DeviceInfo.pushId`,接 APNs 时替换为真实 token。

---

### 3.3 `order_no` 唯一索引

`zb_user_recharge.order_no` 目前**无唯一约束**,而 IAP 与微信/支付宝回调都靠它判重。
配合并发,「先查再写」的写法会漏。SQL 文件第 4.1 节已给出语句,但**先跑第 0.1 节的前置检查**。

---

## 四、执行顺序建议

```
第 1 周  ├─ 1.4 删万能验证码(半小时,风险最低收益最高)
        ├─ 1.1 删公众号充值短路
        └─ 1.2 删 1v1 计费短路

第 2 周  ├─ 1.3 恢复内容审核(需先配 COS 密钥,可能要申请)
        └─ 3.1 确认 userSig 接口 + 返回 expireAt

第 3 周  ├─ 2.1 IAP 校验加固(先过渡方案,Server API v2 排到后面)
        ├─ 2.2 支付接口按 client 拦截
        └─ 2.3 删除 isIosRacking

第 4 周  ├─ 3.2 APNs 接入
        └─ 3.3 索引与对账
```

---

## 五、一个必须提前确认的前提

第 2.2 / 2.3 / 3.2 条都假设 **iOS 端会上架**。

但如果《网络文化经营许可证》《信息网络传播视听节目许可证》还没办下来,
中国区本来就上不了架,这些改造的优先级要重新排 —— 那时候更现实的目标是:

- 先上 TestFlight(不需要资质,但需要 Apple Developer Program)
- 或先出海外版(去掉直播打赏与概率玩法,只留语聊与动态)

**这个决定会影响 P3 的全部工作量,建议在做第 1 周改造的同时就把资质进度确认清楚。**
