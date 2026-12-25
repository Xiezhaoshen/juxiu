# iOS 对齐安卓补齐进度（feat/ios-parity）

本分支在 `origin/main` 基础上补齐「非上架」功能，全部按安卓端真实接口与参数实现，
每块都带单测与本地静态检查。**未改动安卓源码、未触碰其它 worktree。**

## 已完成

| 模块 | 内容 | 代表文件 |
| --- | --- | --- |
| 提现 | 提现申请/记录/详情、支付宝绑定、银行卡多卡管理、提现规则 | `Features/Withdraw/*` |
| 搜索 | 房间/用户搜索 | `Features/Search/*` |
| 公会补充 | 公会流水、公会房间；修正 `isJoin` 误当「已入会」；审核进度接口改 GET；管理员列表/设置/取消（`unionManagerList`、`setManager`、`cancelManager`） | `Features/GuildExtras/*`、`Features/Guild/GuildManagers*`、`GuildModels`、`GuildApplication` |
| 资料编辑 | 昵称/签名/头像/相册/标签/语音介绍；新增生日、省市区选择 | `Features/ProfileEdit/*`、`Features/ProfileExtras/*` |
| 社交关系 | 用户主页（含 TA 的动态、TA 的礼物、拉黑、举报、挚友解除/取消解除）、关注/粉丝/访客、好友申请、挚友/拍拍、情侣、搜索好友 | `Features/SocialRelations/*` |
| 客服/设置 | 客服、帮助、意见反馈/记录、隐私设置、黑名单、联系我们 | `Features/Support/*` |
| 设置补充 | 账号安全、手机验证码改密码、换绑手机号、检查更新、平台教学 | `Features/SettingsExtras/*`、`Features/Auth/*`、`Features/Teaching/*` |
| 消息/私信 | 互动消息；独立系统消息/公会消息页（分页、详情、入会/解约审批）；收到的赞/收到评论；已合入 `feat/im-chat` 的 IM 私信列表与单聊（文本/图片/历史消息/未读清零） | `Features/Message/*`、`Features/MessageExtras/*`、`Features/MessageSegments/*`、`Features/Chat/*` |
| 邀请推广 | 推广中心（我的邀请/账单明细、今日/累计）、邀请收益、分享图/二维码、邀请规则 | `Features/Invite/*`、`Features/WalletExtras/InvitationEarningsViewController.swift` |
| 星钻兑换 | 星钻→星币，档位/比例/全部/余额校验 | `Features/Exchange/*` |
| 商品中心 | 装扮商城、分类商品列表、价格档位购买 | `Features/GoodsShop/*` |
| 榜单补充 | 公会实时榜、小时榜（本期/上期，直播/语聊） | `Features/RankingExtras/*` |
| 我的房间/主播 | 主播中心、我的房间、开播记录（按天、时间筛选） | `Features/AnchorCenter/*`、`Features/MyRooms/*` |
| 房间玩法 | 心愿单（主播增删/观众送满）、红包（拼手气/口令、抢红包、倒计时）、送礼记录、背景、音乐（TRTC BGM + 跨端信令同步 + 本地音乐上传）、KTV（跨端点歌/演唱状态刷新）、节目单、竞拍/拍拍、牵手关系、换房型、游戏只读列表 | `Features/Wishlist/*`、`Features/RedPacket/*`、`Features/RoomGiftRecords/*`、`Features/RoomExtras/*` |
| 房间常用语 | `direct/directStockWord/{stockList,addStock,editStock,deleteStock}`；房间更多 → 常用语，可新增/编辑/删除，点选发公屏 | `Features/RoomExtras/RoomStockWords*` |
| 房间管理 | 房间设置（`chatRoomSettings`）、管理员（`emceeList`/`addEmcee`/`emceeDown`）、禁言用户（`bannedDirectList` + `directBannedDuration/list`）、房间流水（`roomWater`/`roomWaterList`）、清除用户礼物值、发送弹幕、发送公屏后记录（`recordRoomChat`） | `Features/RoomExtras/RoomManage*`、`RoomSettings*`、`RoomEmcee*`、`RoomBannedList*`、`RoomWater*` |
| PK / 心动连线 | PK 邀请/审核/取消/开始/结束/当前记录/候选房间/失败原因；心动连线阶段推进/查询/设置良缘关系/牵手失败；房间内处理 PK 邀请 IM | `Features/RoomExtras/RoomPK*`、`RoomHeartConnect*`、`Features/Room/RoomViewController.swift` |
| 麦位 / 电台 | 主持人上麦、邀请上麦、上麦申请审核、摄像头开关、电台麦位价格/购买 | `Features/VoiceRoom/RoomSeatAdminViewController.swift`、`SeatService.swift` |
| 房间更多 | 热度卡列表/使用、福袋礼物、已结束歌单、我的房间详情、房间号生成、房间类型回退 | `Features/RoomExtras/RoomHotCard*`、`RoomLuckyBox*`、`RoomFinishedSongs*`、`RoomRecordDetails*`、`BroadcastSetupViewController.swift` |
| 红包详情 | 红包领取记录 `packetDetails` | `Features/RedPacket/*` |
| 用户扩展/安全 | 青少年状态、游戏入口开关、私信禁言检查、清除等级权限与清除、心动连线用户列表、关注备注、房间拉黑列表、忘记密码 | `Features/SettingsExtras/UserExtendService.swift`、`Features/Settings/*`、`Features/Level/*`、`Features/SocialRelations/*`、`Features/Login/*`、`Features/RoomExtras/RoomShieldingList*` |
| 礼物活动/表情包 | 首充礼物、赠送数量、礼物福利、冠名记录、挚友送礼校验/申请、幸运盒子购买；聊天表情包列表/赠送 | `Features/Gift/GiftActivity*`、`Features/Chat/Meme*`、`Features/SocialRelations/BestFriendPanelViewController.swift` |
| 公会流水/发放 | 公会房间流水、给成员发金币 | `Features/GuildExtras/GuildRoom*`、`Features/Guild/GuildManageViewController.swift` |
| 音乐库删除 | `music/music/deleteMusic` | `Features/RoomExtras/RoomMusicViewController.swift` |
| 资质/随机昵称 | 资质证明列表、随机昵称 | `Features/SettingsExtras/QualificationListViewController.swift`、`Features/ProfileEdit/EditNameViewController.swift` |
| 游戏/大转盘 | 游戏列表、右侧游戏、开始/停止/结束、游戏麦位；大转盘列表/抽奖次数/抽奖/记录 | `Features/RoomExtras/RoomGame*`、`RoomTurnplate*` |
| 兑换 | 兑换页支持「钻石兑换」(`goldExchange`) / 「星钻兑换」(`goldExchangeTwo`)，分别读 `diamondNum` / `beDiamondNum` | `Features/Exchange/*` |
| 上传签名/三方绑定 | COS/STS 签名、`bindOpenId`/`bindWxOpenId` 服务封装；直传与微信绑定受阻于外部 SDK | `Features/SettingsExtras/MiscService.swift`、`UserExtendService.swift` |
| 注册/资料完善 | 注册页（验证码/密码/邀请码/协议）、注册后资料完善（性别/昵称/生日/签名/头像）、协议 WebView | `Features/Login/RegisterViewController.swift`、`ProfileSetupViewController.swift`、`Features/Teaching/AgreementWebViewController.swift` |
| 公会设置/邀请/踢人 | 简介/头像/加入开关、邀请好友、移除成员 | `Features/Guild/GuildSettingsViewController.swift`、`GuildInviteViewController.swift`、`GuildManageViewController.swift` |
| 自定义表情管理 | 表情列表、上传添加、删除 | `Features/Chat/MemeManageViewController.swift` |
| 动态视频/定位 | 视频发布（与图片二选一）、当前位置展示、详情图片/视频播放 | `Features/Square/DynamicCompose*`、`DynamicDetail*`、`DynamicPost.swift` |
| 客服会话 | 客服账号直接打开 C2C 私信 | `Features/Support/CustomerServiceViewController.swift` |
| 海底探险 | 完整玩法：露珠/海洋生物配置、50s 下注 + 10s 探险倒计时、批量下注（JSON body）、开奖结果、IM `sync_seabed_rewards` 同步、露珠兑换、消费/探险记录、规则 | `Features/RoomSeabed/*` |
| 广场动态 | 点赞/关注、按用户筛选（我的动态/TA 的动态）、举报；评论回复（`queryCommentReply` / `writeReply`，展开/收起、回复某条评论或回复） | `Features/Square/*`、`Features/Report/*` |
| 积分/礼物/靓号 | 积分明细、我的礼物（收到的礼物已点亮/未点亮）、设置称号 | `Features/PointDetails/*`、`Features/MyGifts/*`、`Features/KingName/*` |
| 认证 | 换绑手机号、认证中心接银行卡/换绑入口 | `Features/Auth/*` |
| 支付密码 | 设置/修改；已设置时先 `verPassword` 校验原密码，再 `setPassword`；入口在账号安全 | `Features/SettingsExtras/PayPasswordViewController.swift` |
| 认证中心支付宝 | 认证中心「支付宝认证」复用提现模块的 `AlipayBindViewController` | `Features/Auth/CertificationViewController.swift` |
| 爵位（VIP 中心） | 按线上 `myPeerageBuy` 的真实返回（`RestResult<List<LevelPeerageVo>>` 扁平数组）展示列表与已购状态；购买沿用 IAP `type=3`/`peerageId`/`monthNum`，缺商品 ID 时明确提示，不假装可买 | `Features/Level/Peerage*` |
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
2. **客服会话**：已接通。「平台客服」页的「私信客服」直接打开自研 IM 单聊页（`Features/Chat`），
   另保留客服账号复制、联系我们和意见反馈入口。
3. **微信认证 / 主播签约 / 修改邮箱**：
   - 微信认证：后台 `user/userAccount/bindWxOpenId` 在，但 iOS 还没有微信 SDK、
     Universal Link 与开放平台 iOS 配置；
   - 主播签约（旧 sby）：线上 12/20 `hzyy-app.jar` 内没有任何 `sby` 类或
     `sby/*` 路由，只有 `user/userWithdraw/YZHUseSignContract`。要按旧 sby 做，
     需要后端补 sby 接口和本机 `WbCloudFaceVerifySdk` 的 iOS SDK/licence；
   - 修改邮箱：App 端后台没有改邮箱接口，安卓的 `URL_CHANGE_EMAIL` 也是空字符串。
   - 修改支付密码已用 `setPassword`/`verPassword` 实现，不再属于缺口。
4. **谁邀请了我 / 解绑邀请 / 邀请收益排行 / 我赠送的礼物**：后端无
   `userAccount/getMyInviteUser`、`user/userInvite/unbind`，`donate*` 也只支持收到的礼物。
5. **充值记录、收益汇总、订单**：后端无 `userAccount/rechargeBill`、
   `individual/revenueInformation` 和订单历史接口；iOS 充值只能走 IAP。
   「VIP 中心」已确认就是爵位，展示已做；爵位的 IAP 商品 ID 尚未下发，
   所以购买按钮目前明确显示未配置。
6. **消息新增关注/收藏**：后端无 `message/queryUserMessage`，互动消息里也没有对应类型。
7. **消息通知、语言切换**：消息通知已由「我的 → 权限管理 → 通知」跳转系统设置；
   语言切换仍未做（App 目前只有简体中文资源，未做多语言包）。
8. **其它概率/投注游戏**（大转盘、钓鱼、种田、狼人杀、三角游戏等）：按产品口径
   只保留**海底探险**，其余游戏不再要求实现；「我的 → 游戏扩展」入口已移除，
   对应接口常量/服务仍保留以维持接口覆盖。
9. **房间音乐/KTV**：跨端 `start_play`/`stop_play`（音乐）与 `start_sing`/`stop_sing`（KTV，
   刷新已点/演唱状态）已接入；房主端 BGM 走 TRTC `TXAudioEffectManager` 混音发布，
   本地音乐上传走 `common/fileUploadAli` + `music/music/addMusic`。KTV 后端没有伴奏音频
   地址，因此只同步点歌/演唱状态，不做 KTV 伴奏播放；`directUserOriginal/chooseSong`
   点唱厅链路未接。
10. **iOS 弹幕/隐藏守护榜**：`user/userPower` 无对应字段，页面已注明暂不支持。
11. **TRTC 真机联调**：本机无 macOS/Xcode，推拉流、跨房 PK、美颜等只能在 CI/真机验证。
12. **线上接口与源码版本不同步（2026-12-22 实查）**：线上
    `/opt/huazhou/app/hzyy-app.jar` 是 12/20 构建的，在线 Swagger 共 437 条路径；
    工作区这份 `后台源码` 是 12/5 的。线上确实没有 `sby/*`、`rechargeBill`、
    `revenueInformation`、`getMyInviteUser`、`userInvite/unbind`、`queryUserMessage`、
    `changePayPassword`、`updatePayPasswordByOld`、App 改邮箱；但
    `bindWxOpenId`、`bindUserAccount`、`setPassword`、`verPassword`、`applePay`、
    `myPeerageBuy`、`inviteUserList/inviteIncomeList/myInviteDetail` 都在。
    后续比较接口必须以线上或最新后端源码为准。

## 验证

- `Scripts/lint_swift.py`、`lint_symbols.py`、`lint_imports.py`：ERROR 0。
- `Scripts/check_api_params.py`：参数不匹配 0 条。
- `Scripts/check_api_paths.py`：449 条后端路径 / 116 条客户端路径，0 不匹配。
- 补充审计：全部 Swift 接口常量与后端对照 0 缺失；全部可解析的 HTTP 方法对照 0 不一致。
- 新增单测覆盖：提现、搜索、公会流水/成员语义、资料编辑、社交、客服设置、邀请、
  兑换、商品、榜单、我的房间/开播记录、心愿单、红包、动态、手机号、举报、送礼记录、
  积分、礼物、靓号、设置、消息、房间扩展等。
- 2026-12-22 追加：爵位按线上 `myPeerageBuy` 真实返回结构补充解析测试；
  支付密码补充 6 位数字校验、修改/首次设置、账号响应解析测试。
  本轮 `lint_swift/lint_symbols/lint_imports`、`check_api_paths/params/methods` 均 0 error。

## 2026-12-22 晚间补充

- 福利活动页（头像框 / 铭牌）、房间榜单入口
- 房间封面上传（`chatRoomSettings.image`）
- 用户主页送礼（`goods/goods/giveGift`，无房间上下文）
- 分享房间给好友 / 系统分享
- 关于我们、权限管理

- 20 条安卓未引用游戏接口：`Features/Games/GameExtrasService.swift` + `GameExtrasViewController`（小猫钓鱼/杀鬼子/挖矿/捞月湖/狼人杀身份）

## 2026-12-23 全量自检与修复

本轮自查：CI 仅跑静态检查时看不出完成度，先跑全部静态检查 + 线上 Swagger 对照，
再下载模拟器截图与单测日志逐项核对界面、可达性与真实接口行为。

已修复：

- **首页分类不生效**：原实现固定 6 个标签、只请求 `type=1`，再拿不存在的 `tagName` 前端过滤，
  所以切任何分类都显示全部房间。现按安卓 `HomeRecommendFragment` 模型：固定「关注/推荐/派对」，
  其余取 `directTags/list`；参数分别为 `status=1` / `type=1` / `directTypeId` / `directTagsId`。
  派对下补 音频/小窝/KTV 房型(2/3/4)。并发请求加版本号，防止切频道时旧响应覆盖新结果。
- **首页轮播一直为空**：`banner/list` 不带 `place` 线上返回空，现按安卓合并 `place=1` 与 `place=6`
  并去重；补自动轮播、点击跳转（skipType 2/3 用新 `WebPageViewController`，其余看大图）、
  视频 banner 取首帧封面。
- **首页品牌图盖住搜索框/开播按钮**：安卓是 35% 透明度的背景装饰，现改为半透明并压到搜索栏下层。
- **房间里长按麦位「设置管理」**：原来只弹「接口待接入」，现调用 `addEmcee(isEmcee:)` 设/取消管理员；
  `SeatModel` 增加 `role` 解析 `userIdentity`，区分房主/管理/观众。
- **访客页私信**：原为占位提示，现复用 `ChatDetailViewController` 并先查私信禁言。
- **房间用户卡片关注**：删除走不到的占位分支（关注已由 `UserCardView` 自己处理）。
- **互动消息分段**：消息页「互动消息」现可切 全部 / 收到的赞 / 收到评论（`MessageSegmentsViewController` 原不可达）。
- **互动消息头像**：`avatar` 优先于 `imgUrl`，与安卓一致（之前显示的是动态内容图而不是用户头像）。
- **绑定邀请人**：推广中心加入「绑定邀请人」，走 `user/userInvite/saveData(inviteCode)` 并做前端校验。
- **常见问题**：`CommonProblemViewController` 原不可达，已挂到「我的 → 更多服务」。
- **我的页头像被导航栏裁切**：header 顶部留出 50，避免 76pt 头像压到安全区外。
- **二级页面被自绘底栏盖住**：系统 tabBar 早已隐藏，但自绘底栏一直留在最上层。
  现在主 Tab 显示、push 出来的页面由导航代理自动收起，并同步收掉底部安全区。
- **互动消息分页与点击**：`interactMessageList` 补 `pageNum/pageSize` 与上拉加载；
  点评论(type 5)进用户主页，点赞进动态详情。动态详情页新增按 ID 拉 `queryById` 的入口；
  收到的赞/收到的评论页改为逐页拉全后再按 type 过滤（避免某页无该类型时漏数据）。
- **搜索栏**：去掉会把搜索栏永久隐藏的关闭按钮；右上角开播按钮的手势不再被搜索栏点击吞掉。
- **截图覆盖**：CI 截图任务从 4 个 Tab 扩到 15 张（新增钱包、资料编辑、设置、邀请、认证、
  公会、榜单、互动消息、主播中心、我的房间、礼物活动 11 个二级页面）。
- **测试**：新增 `Tests/HomeBannerTests.swift`（轮播合并/去重、频道参数、标签解析）、
  `RoomAbilityTests` 补麦位角色解析，`MessageItemTests` / `MessageSegmentsTests` 补互动头像、
  跳转字段与资源 ID。共约 590 个用例。
- **静态检查工具**：`lint_symbols.py` 支持 `nonisolated` 修饰符，避免误报。
- **接口核对**：修复 `RoomBackdrop.list` 多余的 GET 候选（Swagger 只有 POST）；
  其余 `config/clientConfig`、`user/device/register` 为本项目对后端的扩展约定，线上未部署，调用处已有兜底。

仍依赖外部条件（未变）：实名活体 SDK、微信 SDK、TUICallKit/TUIKit、Apple 账号与 IAP 商品 ID、
线上缺失的 sby / rechargeBill / revenueInformation 等后端接口。

## 2026-12-24 范围调整与继续补齐

产品口径：小游戏只保留**海底探险**，其余概率/投注游戏不再要求实现。

本轮继续补齐（均为不依赖 Apple 账号 / IAP 商品 ID / 第三方 SDK / 线上缺失接口的事项）：

- **开播建房**：`release` 的 `image` 是线上必填项，之前没传会导致建房失败。开播页新增封面选择与上传；
  右上角生成的房间号现在会随 `directShowId` 提交；新增选填房间密码 `directPassword`；
  表单加了滚动容器，小屏也能完整填写。
- **靓号登录**：登录页新增「靓号登录」，走 `user/loginByShowId`（`showId / password / client / cid`），
  对应安卓 `LoginIdActivity`。
- **榜单规则**：排行榜右上角新增「规则」，四个 tab（财富榜 / 魅力榜 / 周星榜 / 公会榜）分别读取
  `config/queryConfig?configGroup=protocol&configName=*` 的 HTML，对应安卓 `RankingTipsActivity`。
- **客服会话** 已通过「平台客服 → 私信客服」接通自研 IM 单聊（上一轮已做，文档同步修正）。
- **截图覆盖**：模拟器截图任务再加 3 个二级页面（开播 / 靓号登录 / 榜单规则），
  总数从 15 张扩到 18 张。
- **解除良缘关系**：牵手 / 良缘关系列表支持左滑「解除」，调用线上
  `direct/directHeartRate/deleteHeartRate(goodFateId)`（安卓旧包未接）。
- **公屏消息类型**：补齐安卓 `RoomChatMessageAdapter` 的其他消息类型——图片公屏
  (`chat_msg_img`，点击看大图)、@公屏 (`chat_msg_at`)、房间/平台公告、欢迎进房、
  跟随进房、关注主播；发送的公屏现在带 `userName` / `userAvatar`，接收端显示昵称
  而不是用户 ID。
- 新增单测：`LivePublishTests`（release 必填参数）、`LoginIdTests`（靓号登录参数）、
  `RankingRulesTests`（规则 tab 与配置参数）。

仍受外部条件限制：

- 仍未部署的后端接口：sby 签约、rechargeBill、revenueInformation、getMyInviteUser、
  userInvite/unbind、queryUserMessage、getNoReadMessage、改邮箱、情侣/通讯录/联盟等。
- 第三方 SDK 能力：实名活体、微信登录/认证、TUICallKit/TUIKit（群聊、通话、语音/文件消息）、COS/STS 等。
- 语言切换：App 目前只有简体中文资源，尚未做多语言包。
- 真机联调：TRTC 推拉流、跨房 PK、礼物动画、IAP 仍需真机/签名环境验证。

## 2026-12-25 直播配置修复

之前 iOS 直播不工作不是接口问题：iOS 调用的后端接口与 Android 是同一套
（房间列表、进房、开播、obtainUsersig、礼物、麦位等）。真正缺的是客户端 SDK 配置：

- `project.yml` 的 `TENCENT_SDK_APP_ID` 原来是空字符串，`LiveService` / `IMService`
  会直接走「未配置 SDKAppID」降级分支，不初始化 TRTC/IM。现已填入 **1600143355**
  （与 Android `GenerateTestUserSig.SDKAPPID` 一致，它是应用标识不是密钥）。
- 根目录 `Podfile` 里 TRTC / IM / SVGAPlayer 三个 Pod 原来是注释状态，本地
  `pod install` 不会装 SDK。现已取消注释，和 CI 的「Build with SDKs」使用同一组 Pod。
- userSig 仍由服务端 `user/obtainUsersig` 签发，iOS 不保存 Android 那份 SECRETKEY。
  登录成功后 `LoginService.completeSignIn` 会自动补拉 userSig。

本地启用步骤：`pod install` → 打开 `JuxiuLive.xcworkspace` → 运行。
真机才能验证摄像头推流；模拟器没有摄像头，只能验证拉流/页面。


