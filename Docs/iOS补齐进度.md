# iOS 对齐安卓补齐进度（feat/ios-parity）

本分支在 `origin/main` 基础上补齐「非上架」功能，全部按安卓端真实接口与参数实现，
每块都带单测与本地静态检查。**未改动安卓源码、未触碰其它 worktree。**

## 已完成

| 模块 | 内容 | 代表文件 |
| --- | --- | --- |
| 提现 | 提现申请/记录/详情、支付宝绑定、银行卡多卡管理、提现规则 | `Features/Withdraw/*` |
| 搜索 | 房间/用户搜索 | `Features/Search/*` |
| 公会补充 | 公会流水、公会房间；修正 `isJoin` 误当「已入会」；审核进度接口改 GET | `Features/GuildExtras/*`、`GuildModels`、`GuildApplication` |
| 资料编辑 | 昵称/签名/头像/相册/标签/语音介绍；新增生日、省市区选择 | `Features/ProfileEdit/*`、`Features/ProfileExtras/*` |
| 社交关系 | 用户主页（含 TA 的动态、TA 的礼物、拉黑、举报）、关注/粉丝/访客、好友申请、挚友/拍拍、情侣、搜索好友 | `Features/SocialRelations/*` |
| 客服/设置 | 客服、帮助、意见反馈/记录、隐私设置、黑名单、联系我们 | `Features/Support/*` |
| 设置补充 | 账号安全、手机验证码改密码、换绑手机号、检查更新、平台教学 | `Features/SettingsExtras/*`、`Features/Auth/*`、`Features/Teaching/*` |
| 消息 | 互动消息；独立系统消息/公会消息页（分页、详情、入会/解约审批）；收到的赞/收到评论 | `Features/Message/*`、`Features/MessageExtras/*`、`Features/MessageSegments/*` |
| 邀请推广 | 推广中心（我的邀请/账单明细、今日/累计）、邀请收益、分享图/二维码、邀请规则 | `Features/Invite/*`、`Features/WalletExtras/InvitationEarningsViewController.swift` |
| 星钻兑换 | 星钻→星币，档位/比例/全部/余额校验 | `Features/Exchange/*` |
| 商品中心 | 装扮商城、分类商品列表、价格档位购买 | `Features/GoodsShop/*` |
| 榜单补充 | 公会实时榜、小时榜（本期/上期，直播/语聊） | `Features/RankingExtras/*` |
| 我的房间/主播 | 主播中心、我的房间、开播记录（按天、时间筛选） | `Features/AnchorCenter/*`、`Features/MyRooms/*` |
| 房间玩法 | 心愿单（主播增删/观众送满）、红包（拼手气/口令、抢红包、倒计时）、送礼记录、背景、音乐、KTV、节目单、竞拍/拍拍、牵手关系、换房型、游戏只读列表 | `Features/Wishlist/*`、`Features/RedPacket/*`、`Features/RoomGiftRecords/*`、`Features/RoomExtras/*` |
| 广场动态 | 点赞/关注、按用户筛选（我的动态/TA 的动态）、举报 | `Features/Square/*`、`Features/Report/*` |
| 积分/礼物/靓号 | 积分明细、我的礼物（收到的礼物已点亮/未点亮）、设置称号 | `Features/PointDetails/*`、`Features/MyGifts/*`、`Features/KingName/*` |
| 认证 | 换绑手机号、认证中心接银行卡/换绑入口 | `Features/Auth/*` |
| 开播 | 房主以 TRTC anchor 进房，开本地预览与本地音频 | `RoomViewController.swift` |
| 账单 | 修复金币/星钻账单接口误用 POST（后端是 GET） | `BillListViewController.swift` |

## 字段/接口层修正（实现时发现）

- 公会 `Union.isJoin` 是「允许申请加入」，不是「当前用户已入会」；已改为用 `userStatus`。
- 动态关注字段是 `isAtt`（不是 `isAttention`），动态点赞补上了 `dynamic/dynamicPraise/add`。
- 公会审核进度 `union/union/applyDetail` 是 GET，金币/星钻账单 `integralList`/`diamondTwoList` 是 GET，均已修正。
- `extract_api_params.py` 兼容 `@GetMapping (` 带空格写法，后端路径从 448 条增加到 449 条。
- 系统消息接口 `message/systemList` 需按 `msgType` 区分系统(0)/公会(6)；互动消息另走 `message/interactMessageList`。
- 消息里的「赞/评论」实际是互动接口 `message/interactMessageList` 按 `type` 过滤（赞 3/4、评论 5）；后端没有收藏/新增关注类型。
- 积分过滤参数后端是 `inOut`（安卓传的 `type` 后端不认）。
- 房间背景列表在 `direct/directSeeding/backdropList`（POST），换房型实际接口是 `direct/directSeedingType/updateSeedingType`。
- 平台教学配置是 `config/queryConfig?configGroup=protocol&configName=teachPlatform`。
- 检查更新走 `app/version/queryLastVersion?type=2`。

## 仍未做（依赖 SDK / 后端缺失 / 合规）

1. **实名活体**：需要腾讯慧眼私有 CocoaPod（`WbCloudFaceVerifySdk`）。UI、校验、
   `faceRecognition` 下单都已就绪，仅缺 SDK 拉起后回调 `recognitionResult`。
2. **客服会话 / 私信**：安卓用 TUIKit 会话；iOS 尚无 TUIKit/IM 单聊页。
   私信聊天页在 `feat/im-chat`（PR #1）。客服页当前展示并复制账号，另提供联系我们/意见反馈。
3. **微信/支付宝认证、主播签约、修改支付密码、修改邮箱**：后端无对应可用接口
   （`sby/*`、`user/user-account/updatePayPasswordByOld`、`userWithdraw/changePayPassword` 等均不存在）。
4. **谁邀请了我 / 解绑邀请 / 邀请收益排行 / 我赠送的礼物**：后端无
   `userAccount/getMyInviteUser`、`user/userInvite/unbind`，`donate*` 也只支持收到的礼物。
5. **充值记录、VIP 中心、收益汇总、订单**：后端无 `userAccount/rechargeBill`、
   `individual/revenueInformation`、VIP 配置/购买接口；iOS 充值只能走 IAP。
6. **消息新增关注/收藏**：后端无 `message/queryUserMessage`，互动消息里也没有对应类型。
7. **消息通知、语言切换**：安卓仅本地存储，无后端接口；iOS 暂无本地化资源，未做。
8. **游戏类**（大转盘、钓鱼、种田、狼人杀、狼人杀/海底、三角游戏等）：接口存在但属于
   概率/投注玩法，上架版不能直接放，需按合规方案单独裁剪；当前仅提供不涉及投注的房间
   游戏只读列表 `direct/directGame/list`。
9. **房间音乐/KTV 的跨端同步**：后端切歌/点歌已实现，但 iOS 既有 IM/房间层尚未消费
   `start_play`/`stop_play` 信令，其他端不会跟随切歌；未接 TRTC BGM、未做本地音乐上传、
   未做 `directUserOriginal/chooseSong` 点唱厅链路。KTV/音乐页使用本机 `AVPlayer`。
10. **iOS 弹幕/隐藏守护榜**：`user/userPower` 无对应字段，页面已注明暂不支持。
11. **TRTC 真机联调**：本机无 macOS/Xcode，推拉流、跨房 PK、美颜等只能在 CI/真机验证。

## 验证

- `Scripts/lint_swift.py`、`lint_symbols.py`、`lint_imports.py`：ERROR 0。
- `Scripts/check_api_params.py`：参数不匹配 0 条。
- `Scripts/check_api_paths.py`：449 条后端路径 / 116 条客户端路径，0 不匹配。
- 补充审计：全部 Swift 接口常量与后端对照 0 缺失；全部可解析的 HTTP 方法对照 0 不一致。
- 新增单测覆盖：提现、搜索、公会流水/成员语义、资料编辑、社交、客服设置、邀请、
  兑换、商品、榜单、我的房间/开播记录、心愿单、红包、动态、手机号、举报、送礼记录、
  积分、礼物、靓号、设置、消息、房间扩展等。
