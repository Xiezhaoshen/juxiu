# 接口参数核对表

> 用 `Scripts/extract_api_params.py` 从后端 Controller 签名直接提取参数名,
> 与客户端实际传参逐条比对。
>
> **为什么需要这张表**:接口路径可以从 Android 的 `BaseRequestApi` 抄,
> 但**参数名抄不到** —— 只能读后端 Controller。猜错的后果是接口 404、
> 或返回成功但数据为空。这类错误静态检查完全不覆盖。

生成方式:

```bash
python Scripts/extract_api_params.py            # 全部 448 个接口
python Scripts/extract_api_params.py RestUnion  # 只看某个 Controller
```

---

## 一、本轮修复的重大问题

### 1. `live/` 前缀整组不存在

客户端 `SeatService` 原来用 `live/directSeeding/*`,那是从 Android 常量表抄的。
但**本套后端 `/api/v1/live/*` 一条都不存在**:

```
$ python Scripts/extract_api_params.py | grep '/api/v1/live/'
(无输出)
```

后果:申请上麦、下麦、封麦、禁言、换麦、麦位申请列表 —— **6 个核心房间操作全部 404**。

原因分析:Android 的 `BaseRequestApi` 里同时存在 `direct/directSeeding/*` 和
`live/directSeeding/*` 两套常量,说明这份 Android 源码对应过多个后端部署。
抄常量只能证明「某处曾这样调过」,**不能证明当前这套后端支持它**。

已全部改为 `direct/directSeeding/*`。

### 2. 参数名逐个修正

| 接口 | 我原来传 | 后端实际 |
|---|---|---|
| `direct/directSeeding/directDetail` | `id` | **`directSeedingId`** |
| `direct/directSeeding/heartbeat` | `directId` | **`directSeedingId`** |
| `direct/directSeeding/viewsList` | `directId` | **`directSeedingId`** |
| `direct/directSeeding/userSeat` | 路径 `live/...` | **`direct/...`** + `directId`/`barleyNum` ✓ |
| `direct/directSeeding/closedSeat` | `barleyNum` | **`wheatId`**(麦位记录 ID) |
| `direct/directSeeding/bannedDirect` | `userId` | **`outUserId`** + `duration` |
| `direct/directSeeding/verseSeatAudit` | `id`/`status` | **`mackId`/`auditStatus`** |
| `union/union/unionUserList` | 路径 | **`union/unionUser/unionUserList`** |
| `union/union/detail` | `id` | **`unionId`** |
| `union/union/unionList` | `name` | **`keyword`** + `sortType`/`sortWay` |

### 3. 行为修正

- **踢人不再复用「下麦」接口**。后端有独立的 `kickOutRoom(directId, outUserId)`,
  原来复用 `initiativeSeat` 会把「踢出房间」和「下麦」混为一谈 —— 权限语义完全不同。
- **审批上麦用 `mackId`(申请记录 ID),不是 `userId`**。传错会审批到错误的人。

---

## 二、已核对一致的接口

| 接口 | 参数 |
|---|---|
| `user/login` | `mobile` / `password` / `client` / `cid` / `isCancel` |
| `user/loginForCaptcha` | `mobile` / `captcha` / `event` |
| `user/changePwd` | `type` / `oldPwd` / `newPwd` / `confirmNewPwd` |
| `user/obtainUsersig` | 无参数(由 token 注入 userId) |
| `user/cancelApply` | `cancelId` / `reason` |
| `user/userExtend/openTeenager` | `password` |
| `user/userExtend/otherUserCenter` | `toUserId` / `directId` |
| `user/userFollowersFans/addAttention` | `followUserId` / `directId` |
| `goods/goods/giveGift` | `goodsId` / `goodsNum` / `othUserIds` / `directId` / `pkId` |
| `recharge/applePay` | `productId` / `transactionID` / `receipt` / `transactionDate` / `type` / `peerageId` / `monthNum` |
| `recharge/queryRechargeMenu` | `type` / `isPutaway` |
| `direct/directSeeding/barleyList` | `directId` |
| `direct/directSeeding/userWheatList` | `directId` |
| `direct/directSeeding/cancelUserSeat` | `directId` |
| `direct/directSeeding/initiativeSeat` | `directId` / `type` / `othUserId` |
| `direct/directSeeding/updateWheat` | `seatNum` / `directId` |
| `direct/directSeeding/kickOutRoom` | `directId` / `outUserId` |
| `union/unionUser/unionHandle` | `id` / `status` / `refusalCause` |
| `union/unionUserExit/unionExitHandle` | `id` / `status` / `refusalCause` |
| `union/unionUserExit/outUserList` | `unionId` / `name` |
| `union/unionUser/joinUserList` | `unionId` / `name` |
| `ranking/ranking/directRankList` | `type` / `kind` / `directId` |
| `level/levelWealth/myWealthLevel` | 无参数 |
| `message/interactMessageList` | 无参数 |
| `cancel/cancel/list` | 无参数 |

---

## 三、第二轮修正(存疑项全部查清)

上一版列的 10 个存疑接口,已全部从后端签名确认并修掉:

| 接口 | 结论 | 处理 |
|---|---|---|
| `direct/directSeeding/chatList` | 签名确实只有 `directTypeId`/`directTagsId`,无分页 | 保持现状,分页参数可能由框架注入。**首页能否出数据仍是 P4 第一个要看的点** |
| `goods/goods/giftList` | 签名 `giftList(giftType)`,**无分页** | 改为只传 `giftType`;GiftPanel 的 Tab id 转 Int 作为 giftType |
| `goods/goods/myKnapsackGiftList` | 存在,无参数 | 背包礼物路径由 `user/userKnapsack/myGiftKnapsack` 改为它 |
| `goods/goods/giveKnapsackGift` | 参数 `knapsackId`,不是 `goodsId` | 背包送礼改用 `knapsackId` |
| `goods/goods/wearGoods` | 参数 `knapsackId` | 穿戴改用 `knapsackId` |
| `goods/goods/unWearGoods` | 参数只有一个 `type` | 脱下改为按品类脱,不再传物品 ID |
| `bill/integralBill/integralList` | 参数 `inOut` / `monthDay`,**无分页** | 账单改为按月查 |
| `bill/integralBill/diamondTwoList` | 同上 | 同上 |
| `userAccount/rechargeBill` | **接口不存在** | 删掉「充值」Tab 和对应常量 |
| `message/Message/homeMsgList` | **接口不存在** | 删掉「私信」Tab 和对应常量;私信走腾讯 IM 会话列表 |
| `dynamic/dynamic/list` | 签名 `list(toUserId, type, lon, lat, request)` | 保留分页参数(由 `request` 注入),**信息流能否出数据待验证** |

### 顺带发现:后端可用的消息接口只有两个

```
message/systemList(msgType)
message/interactMessageList
message/systemDetails    (未读数)
message/readAll          (全部已读)
```

没有 HTTP 会话列表 —— 这与「IM 完全依赖腾讯」的判断一致。所以 iOS 消息页现在是
**互动 / 系统** 两个 Tab;私信等接入 TUIKit 后作为独立入口出现。

### 账单页也收敛了

原来三个 Tab(金币/星钻/充值),其中「充值」指向不存在的接口。
现在两个 Tab,且按月查询而不是分页。

---

## 三·补:把核对变成脚本,又找出 8 条

人工核对不可持续。已封装成 `Scripts/check_api_paths.py`:

```
后端 448 条路径 / 客户端 88 条路径:不匹配 0 条(允许清单 2 条)
```

第一次跑出来的 8 条不匹配,全部是**我凭空发明的接口**:

| 我声明的 | 真实情况 | 处理 |
|---|---|---|
| `knapsack/knapsack/queryPageList` | 不存在(那是后台管理端路径) | 删除;背包用 `goods/goods/myKnapsackGiftList` |
| `dynamic/dynamicPraise/add` | **不存在**(只有 `delete`) | 删除;**点赞交互在后端补接口前不要实现** |
| `level/levelWealth/list` | **不存在** | 删除 |
| `level/levelCharm/list` | **不存在** | 删除 |
| `level/levelPeerage/list` | **不存在** | 删除 |
| `union/union/transferUnion` | **不存在**(只有后台管理端) | 删除 |
| `union/union/unionIncomeList` | 不存在 | 用 `union/union/unionRecordList(unionId, type, dateType)` |
| `user/messageUserList` | 不存在 | 删除 |

由此产生两个**功能层面的降级**,已在代码注释里写明:

1. **等级页只有当前等级,没有档位表与进度条。**
   后端只提供 `myWealthLevel` / `myCharmLevel`,没有全表接口。
   不编假数据 —— 编一份档位表比显示不全更糟。

2. **动态不能点赞。** 后端只有取消点赞接口,没有点赞接口。
   这个功能要等后端补。

允许清单里另有 2 条「有意新增、后端未实现」:

| 路径 | 原因 |
|---|---|
| `user/device/register` | APNs 设备绑定(见 `backend-patch/PATCHES.md` 3.2) |
| `config/clientConfig` | 客户端能力开关(替代 `isIosRacking`) |

---

## 六、真机前的实际连通性验证(2026-12-20)

用 Python(OpenSSL)直接请求了线上后端 `https://app.fspenghui.com/hzyy-app/api/v1/`,
**证明后端可用、契约基本正确**:

### 6.1 环境

| 项 | 结果 |
|---|---|
| DNS | `app.fspenghui.com` → `134.175.165.79` |
| TCP 443 | 连通,耗时 0.02s |
| TLS | **TLSv1.3**,证书 CN 正确,有效期至 2027-03-06 |
| 响应信封 | `{code, data, msg, time}` —— 与客户端 `RestResult` 解析一致 |

### 6.2 请求方法(重要发现)

| 接口 | 实测 | 说明 |
|---|---|---|
| `config/queryConfig` | **只接受 GET** | 客户端原来用 POST → **已修正** |
| `direct/directSeeding/chatList` | **只接受 POST** | 客户端用对了 |
| 其余 8 个接口 | GET/POST 均返回 `code:2` | 鉴权先于方法校验,无法据此判断方法 |

### 6.3 参数名验证

| 接口 | 实测响应 | 结论 |
|---|---|---|
| `user/login`(mobile/password/client/isCancel) | `code:0 用户不存在` | **参数名全部正确** |
| `sms/aliSend`(mobile/event) | `code:1 验证码发送成功` | **参数名正确** |
| `config/queryConfig`(configGroup/configName) | `code:1`,data 为单个对象 `{configGroup,configName,configValue,title}` | 结构可被 `JSONObject` 接住 |

### 6.4 鉴权语义验证

所有需登录接口返回 `code: 2 "您的登录已过期,请重新登录"` ——
**证实客户端 `tokenExpiredCode = 2` 的判断是正确的**,且该错误会触发全局登出逻辑。

### 6.5 一个待确认的疑点

`sms/aliSend` 用**不存在的手机号**也返回 `code:1 验证码发送成功`。
可能是:①后端异步发送、不校验号码真实性;②配置了测试模式(`test-msg`)。

> 这一点要问后端确认 —— 如果生产环境对任意号码都返回成功,
> 那么「验证码发送失败」这类错误永远不会在前端暴露。

### 6.6 HTTP 方法:发现并修正 18 处错误

后端有相当一部分接口**只接受 GET 或只接受 POST**。方法用错时返回的是
`code:0` + 「不支持POST请求方法」——**不是错误码**,很容易被当成"接口没数据"。

基准来自 Android 端实际调用(`getAsync` / `postAsync`),那是跑通的生产代码。

| 接口 | 原写法 | 应为 |
|---|---|---|
| `cancel/cancel/list` | POST | GET |
| `user/getCancelApplyStatus` | POST | GET |
| `goods/goods/myDressCenter` | POST | GET |
| `goods/goods/wearGoods` | POST | GET |
| `goods/goods/unWearGoods` | POST | GET |
| `goods/goods/giftList` | POST | GET |
| `goods/goods/myKnapsackGiftList` | POST | GET |
| `level/levelPeerage/myPeerageBuy` | POST | GET |
| `ranking/ranking/userRankList` | POST | GET |
| `ranking/ranking/directRankList` | POST | GET |
| `ranking/ranking/unionRankList` | POST | GET |
| `recharge/queryRechargeMenu` | POST | GET |
| `dynamic/dynamicComment/list` | POST | GET |
| `dynamic/dynamic/list` | POST | GET |

共修正 **18 个调用点**(同一接口在不同文件被调用多次)。

### 6.7 已固化为 CI 检查

新增 `Scripts/check_api_methods.py` + 基准表 `Scripts/api-methods.json`(54 条路径)。
它**不依赖后端源码**,所以在 CI 上会真正执行:

```
检查 64 个调用点 / 基准 54 条路径:可比对 32 个,方法不一致 0 个
```

以后再写错方法,CI 会直接报 `ERROR xxx.swift:N  路径  客户端用 POST,应为 GET`。

### 6.8 全部路径的线上实测(76 条,2026-12-20)

把客户端引用的 106 条路径逐条打了一遍线上后端(跳过 30 条写入类):

| 结果 | 数量 | 说明 |
|---|---|---|
| 公开可用 `code:1` | 1 | `direct/directSeeding/chatList` 无需登录直接返回数据 |
| 需登录 `code:2` | 70 | **路径全部存在**,只是没带 token |
| 方法不符 | 1 | `direct/directTags/homeTagList` 只接受 GET(已在代码注释标注) |
| 看似异常、实为缺参 | 4 | 见下 |

那 4 条"异常"实际上是**后端在告诉我它要什么参数**,而这些参数名与客户端完全一致:

| 接口 | 后端响应 | 客户端实际传的 |
|---|---|---|
| `config/queryConfig` | 缺少参数,configGroup 不存在 | `configGroup` ✓ |
| `user/mobileThirdLogin` | 缺少参数,openId 不存在 | `openId` ✓ |
| `user/phoneOneLogin` | 缺少参数,mobileToken 不存在 | (未实现,预留) |
| `common/fileUploadAli` | 系统开了小差(没传文件) | multipart `file` ✓ |

**结论:76 条路径中,0 条路径错误。** 唯一需要改的是 `homeTags` 的 GET 方法。

> 跳过的 30 条是会写数据的接口(注册/登录/支付/送礼/开播/绑定等),
> 未在无授权状态下调用 —— 它们只能由持测试账号的人验证。

这一轮暴露的问题比前面 24 轮加起来都严重:**路径和参数名是接口调用的地基,
而它恰好是静态检查覆盖不到的部分**。

补的做法是:

1. `Scripts/extract_api_params.py` 从后端 Controller 签名提取「路径 → 参数名」
2. `Scripts/check_api_paths.py` 做全量路径比对,**零容忍**——客户端调用的每条路径
   必须在后端存在,或有明确的白名单理由
3. 本文件作为核对结果的留档

**建议**:以后每接入一个新接口,先跑一次这两个脚本,再写客户端调用。
这比事后发现 404 便宜得多。

> 两个脚本都要读后端源码,所以**只能在有后端源码的机器上跑**。
> 在 CI 上 `check_api_paths.py` 会打印「未读取到后端源码」并跳过,
> 这是设计如此,不是失败。

---

## 七、用测试账号做的真机级验证(2026-12-20)

用一个测试账号登录后,逐接口取回真实报文,发现并修正了一批**静态检查抓不到的错误**。

### 7.1 已确认正确的部分

| 项 | 实测 |
|---|---|
| 登录 `user/login(mobile,password,client,isCancel)` | `code:1`,data 为 `{token, userVo}` |
| 鉴权头 | `TOKEN: <jwt>`,token 607 字符 |
| 分页结构 | `data = {code, msg, rows, total}` —— 客户端 `PageResult` 读 `rows` ✓ |
| `RoomSummary` 字段 | `id/title/image/nickname(userName)/userId/roomType/directStatus/popularityNum` 全部命中 ✓ |
| `ProfileSnapshot` 字段 | `id/nickname/avatar/showId/sex/age/signature` 全部命中 ✓ |
| `DynamicPost` 字段 | `id/userId/nickname/content/createTime/praiseNum/discussNum/isPraise` ✓ |

### 7.2 修正:HTTP 方法(6 处)

| 接口 | 原 | 正 |
|---|---|---|
| `union/union/unionList` | POST | GET |
| `union/union/detail` | POST | GET |
| `user/userExtend/myUserCenter` | POST | GET |
| `user/userExtend/otherUserCenter` | POST | GET |
| `user/userExtend/getUserMoney` | POST | GET |

### 7.3 修正:排行榜 `type` 取值错了

后端注释与实测一致:`1 财富榜 / 2 魅力榜 / 3 周星榜`。
原代码写的是 `贡献=1 / 财富=2 / 魅力=3`,**会拿到另一张榜的数据**。

- `RankScope` 改为 `wealth=1 / charm=2 / weeklyStar=3`
- 周星榜必须补 `weekKind`(1 魅力 / 2 贡献),否则返回「周星种类有误」
- `RankTable.Kind` 同步修正

### 7.4 修正:排行榜条目字段名

实测 `data.rankList[i]` 是一条**完整用户对象**:

| 语义 | 真实字段 | 原代码读的 |
|---|---|---|
| 名次 | `userRank` | `rank` ❌ |
| 数值 | `rankIntegralNum` | `integralNum` ❌(后者只在 `data` 顶层,表示当前用户) |
| 用户主键 | `id` | `userId` ❌ |
| 头像 | `avatar` | `userImage` ❌ |

结果:榜单**名次全 0、分数全 0、点头像看不了人**。已全部修正。

### 7.5 修正:`JSONArrayPayload` 不认 `rankList`

榜单把数组放在 `data.rankList`,而它只找 `rows/list/tabList/typeList`
→ 拿到空数组,榜单页空白。已补 `rankList`。

### 7.6 修正:`userAvatar` 字段名(6 处)

用全局扫描把 `userImage/avatar/headImg` 的候选列表补上 `userAvatar`。
影响:公会成员、榜单、动态、评论、麦位、申请列表的头像。

### 7.7 ⚠️ 发现后端安全问题(需后端修复)

`ranking/ranking/userRankList` 返回的 `rankList` 里,**每个条目是完整的用户实体**,
包含:

```
password: "25e5e9c4c60f18d0e43d32425315b15a"
salt:     "IrtEPkvM"
mobile:   "13415840380"        ← 明文手机号
```

**任何登录用户拉一次排行榜,就能拿到全站用户的手机号与密码哈希。**

同理 `myUserCenter` 也返回 `password` / `salt` / `mobile`。

建议:在 VO 层用 `@JsonIgnore` 或改为专门的排行 VO,只暴露
`id / nickname / avatar / userRank / rankIntegralNum` 五个字段。