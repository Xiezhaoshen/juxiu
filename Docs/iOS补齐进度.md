# iOS 对齐安卓补齐进度（feat/ios-parity）

本分支在 `origin/main` 基础上补齐「非上架」功能，全部按安卓端真实接口与参数实现，
每块都带单测与本地静态检查。**未改动安卓源码、未触碰其它 worktree。**

## 已完成

| 模块 | 内容 | 代表文件 |
| --- | --- | --- |
| 提现 | 提现申请/记录/详情、支付宝绑定、银行卡多卡管理、提现规则 | `Features/Withdraw/*` |
| 搜索 | 房间/用户搜索 | `Features/Search/*` |
| 公会补充 | 公会流水、公会房间；修正 `isJoin` 误当「已入会」 | `Features/GuildExtras/*`、`GuildModels` |
| 资料编辑 | 昵称/签名/头像/相册/标签/语音介绍 | `Features/ProfileEdit/*` |
| 社交关系 | 用户主页、关注/粉丝/访客、好友申请、挚友/拍拍、情侣、搜索好友 | `Features/SocialRelations/*` |
| 客服/设置 | 客服、帮助、意见反馈/记录、隐私设置、黑名单、联系我们 | `Features/Support/*` |
| 邀请推广 | 推广中心（我的邀请/账单明细、今日/累计）、分享图/二维码、邀请规则 | `Features/Invite/*` |
| 星钻兑换 | 星钻→星币，档位/比例/全部/余额校验 | `Features/Exchange/*` |
| 商品中心 | 装扮商城、分类商品列表、价格档位购买 | `Features/GoodsShop/*` |
| 榜单补充 | 公会实时榜、小时榜（本期/上期，直播/语聊） | `Features/RankingExtras/*` |
| 我的房间 | 我的房间、开播记录（按天、时间筛选） | `Features/MyRooms/*` |
| 房间玩法 | 心愿单（主播增删/观众送满）、红包（拼手气/口令、抢红包、倒计时）、送礼记录 | `Features/Wishlist/*`、`Features/RedPacket/*`、`Features/RoomGiftRecords/*` |
| 广场动态 | 点赞/关注、按用户筛选（我的动态/TA 的动态）、举报 | `Features/Square/*`、`Features/Report/*` |
| 认证 | 换绑手机号、认证中心接银行卡/换绑入口 | `Features/Auth/*` |
| 开播 | 房主以 TRTC anchor 进房，开本地预览与本地音频 | `RoomViewController.swift` |

## 字段/口子层修正（实现时发现）

- 公会 `Union.isJoin` 是「允许申请加入」，不是「当前用户已入会」；已改为用 `userStatus`。
- 动态关注字段是 `isAtt`（不是 `isAttention`），动态点赞补上了 `dynamic/dynamicPraise/add`。
- `extract_api_params.py` 兼容 `@GetMapping (` 带空格写法，后端路径从 448 条增加到 449 条；
  因此原本被误报的 `dynamic/dynamicPraise/add` 已能校验通过。
- 心愿单/我的房间硬编码路径放进各自的 `extension API`，路径检查 0 不匹配。

## 仍未做（依赖 SDK / 后端缺失 / 合规）

1. **实名活体**：需要腾讯慧眼私有 CocoaPod（`WbCloudFaceVerifySdk`）。UI、校验、
   `faceRecognition` 下单都已就绪，仅缺 SDK 拉起后回调 `recognitionResult`。
2. **客服会话**：安卓用 TUIKit 的 C2C 会话打开平台客服账号，iOS 尚无 TUIKit/IM 单聊页。
   当前页面展示并复制客服账号，另提供联系我们/意见反馈入口。
3. **IM 私信**：`MyVisitorViewController` 的「私信」仍占位；聊天页在 `feat/im-chat`（PR #1）。
4. **微信/支付宝认证、主播签约、修改支付密码**：后端无对应可用接口
   （`user/user-account/updatePayPasswordByOld`、`userWithdraw/changePayPassword` 均未找到）。
5. **谁邀请了我 / 解绑邀请**：后端无 `userAccount/getMyInviteUser`、`user/userInvite/unbind`。
6. **VIP 中心、收益明细、订单、充值账单合并**：后端无 `individual/revenueInformation` 等接口。
7. **游戏类**（钓鱼、种田、狼人杀、海底、三角游戏等）：接口存在但属于概率/投注玩法，
   上架版不能直接放，需按合规方案单独裁剪；本轮未做。
8. **房间音乐/KTV 点歌、拍卖、切房、房间背景、守护关系**：后端对应能力不完整或为
   纯 IM/信令流程，未纳入本轮。
9. **TUIKit / TRTC 真机联调**：本机无 macOS/Xcode，TRTC 推拉流、跨房 PK、美颜等
   只能在 CI/真机验证。
10. **iOS 弹幕/隐藏守护榜**：`user/userPower` 无对应字段，页面已注明暂不支持。

## 验证

- `Scripts/lint_swift.py`、`lint_symbols.py`、`lint_imports.py`：ERROR 0。
- `Scripts/check_api_params.py`：参数不匹配 0 条。
- `Scripts/check_api_paths.py`：449 条后端路径 / 116 条客户端路径，0 不匹配。
- 新增单测覆盖：提现、搜索、公会流水/成员语义、资料编辑、社交、客服设置、邀请、
  兑换、商品、榜单、我的房间/开播记录、心愿单、红包、动态、手机号、举报、送礼记录等。
