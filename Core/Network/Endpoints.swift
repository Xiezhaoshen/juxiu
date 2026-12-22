import Foundation

/// App 端接口路径常量。
///
/// 路径**逐条抄自** Android `BaseRequestApi.java`(1129 行 / 405 个常量),
/// 只摘了当前已接入的部分。新增接口时请同时标注 Android 侧的常量名,便于双向对照。
enum API {

    // MARK: - 上传
    //
    // 后端有多套上传接口:`uploadImagesAli` / `uniImagesUpload` / `fileUploadAli` /
    // `fileUploadBase64Ali` 等。这里用最简单的单文件 multipart。
    static let upload = "common/fileUploadAli"

    // MARK: - 配置
    enum Config {
        /// 运营参数(Android `URL_CONFIG_VALUE` = `config/queryConfig`)
        static let query = "config/queryConfig"
        /// 客户端能力开关(后端新增,见 backend-patch/PATCHES.md 2.3 与 zb_client_config)
        static let clientConfig = "config/clientConfig"
    }

    // MARK: - 账号
    enum Account {
        /// 手机号 + 密码登录
        static let login = "user/login"
        /// 靓号登录(Android `URL_ID_LOGIN`)
        static let loginByShowID = "user/loginByShowId"
        /// 验证码登录
        static let loginByCaptcha = "user/loginForCaptcha"
        /// 一键登录(Android `URL_PHONE_LOGIN`)
        static let phoneOneLogin = "user/phoneOneLogin"
        /// 三方登录
        static let thirdPartyLogin = "user/mobileThirdLogin"
        static let register = "user/register"
        /// 发送短信验证码(Android `URL_CODE`)
        static let sendSmsCode = "sms/aliSend"
        /// 校验验证码(Android `URL_CHECK`)
        static let checkSmsCode = "sms/checkSend"
        /// 获取腾讯 IM / TRTC 的 userSig
        static let obtainUserSig = "user/obtainUsersig"
        /// 我的中心
        static let userCenter = "user/userExtend/myUserCenter"
        /// 余额(金币/钻石/积分)
        static let myMoney = "user/userExtend/getUserMoney"
        /// 游客/首登判断(Android `URL_IS_FIRST_LOGIN`)
        static let isFirstLogin = "user/userExtend/isFirstLogin"
        /// 修改密码。参数:`type`(1 旧密码验证 / 2 手机号验证)、`oldPwd`、`newPwd`、`confirmNewPwd`
        static let changePwd = "user/changePwd"
        /// 青少年模式:设置密码 / 关闭(需校验) / 校验
        static let openTeenager = "user/userExtend/openTeenager"
        static let closeTeenager = "user/userExtend/closeTeenager"
        static let verifyTeenager = "user/userExtend/verifyTeenager"
        /// 注销账号:原因列表 / 提交申请 / 查询状态
        static let cancelReasons = "cancel/cancel/list"
        static let cancelApply = "user/cancelApply"
        static let cancelStatus = "user/getCancelApplyStatus"
        /// 设备与推送 Token 上报。
        /// **后端新增约定**(尚无实现):对应 `zb_user_device` 表,
        /// 见 `backend-patch/PATCHES.md` 3.2 与 `sql/V2_ios_adaptation.sql`。
        static let registerDevice = "user/device/register"

        /// 实名认证:提交资料、取核身工单(Android `URL_FACE_RECOGNITION`)
        static let faceRecognition = "user/userCertification/faceRecognition"
        /// 实名认证:回查核身结果并落库(Android `URL_REAL_NAME_AUTHENTICATION`)
        static let recognitionResult = "user/userCertification/recognitionResult"
    }

    // MARK: - 直播 / 房间
    //
    // ⚠️ 全部走 `direct/directSeeding/*`。
    // Android `BaseRequestApi` 里还有一套 `live/directSeeding/*` 常量,
    // 但**本套后端一条 `/api/v1/live/*` 都不存在**
    // (已用 `Scripts/extract_api_params.py` 从后端 Controller 逐条核对),
    // 照抄会导致全部 404。
    enum Live {
        /// 首页动态标签(Android `URL_ROOM_TAG_LIST`)
        static let tags = "direct/directTags/list"

        /// 首页轮播图。实测:`banner/list`(GET),安卓用的就是它。
        /// 注意不是 `banner/banner/list` —— 那是后台管理端接口,App 端 404。
        static let banners = "banner/list"

        /// 是否在播(直播中返回直播编号)
        static let isLive = "direct/directSeeding/isLive"
        /// 重开上一次的房间
        static let reopen = "direct/directSeeding/reopen"
        /// 首页标签(Android `URL_HOME_TAG_LIST`)。⚠️ 实测只接受 **GET**
        static let homeTags = "direct/directTags/homeTagList"
        /// 房间详情 → 参数 **`directSeedingId`**(不是 `id`)
        static let roomDetail = "direct/directSeeding/directDetail"
        /// 房间详情预判 → `directSeedingId` + `isAfresh`
        static let roomDetailJudgment = "direct/directSeeding/directDetailJudgment"
        /// 首页/推荐房间列表(Android `HomeListFragment` 用的就是它)
        static let roomList = "direct/directSeeding/chatList"
        /// 房间公屏历史 → `directId` + `seconds`
        static let roomChatList = "direct/directSeeding/recentRoomChat"
        /// 在线心跳 → `directSeedingId`
        static let heartbeat = "direct/directSeeding/heartbeat"
        /// 开播前校验 → `directTypeId`
        static let releaseJudgment = "direct/directSeeding/releaseJudgment"
        /// 开播 → `directTypeId` / `title` / `directBackdropId` / `directTagsId`
        static let release = "direct/directSeeding/release"
        /// 退房 → `directSeedingId`
        static let exit = "direct/directSeeding/exitDirect"
        /// 关播 → `directSeedingId`
        static let dissolve = "direct/directSeeding/dissolve"
        /// 房间内礼物列表 → `directSeedingId` + `giftType`
        static let roomGiftList = "direct/directSeeding/directGoodsList"
        /// 观众列表 → `directSeedingId` / `searchData` / `pageNum` / `pageSize`
        static let viewers = "direct/directSeeding/viewsList"
        /// 麦位列表 → `directId`
        static let seatList = "direct/directSeeding/barleyList"
    }

    // MARK: - 礼物
    //
    // 注意:背包礼物列表是 `goods/goods/myKnapsackGiftList`,
    // 没有 `knapsack/knapsack/*` 这套路径(那是后台管理端的)。
    enum Gift {
        /// 礼物列表 → 参数 `giftType`
        static let list = "goods/goods/giftList"
        /// 送礼 → `othUserIds` / `goodsNum` / `goodsId` / `directId` / `pkId`
        static let send = "goods/goods/giveGift"
        /// 背包礼物列表(无参数)
        static let knapsack = "goods/goods/myKnapsackGiftList"
        /// 背包送礼 → 用 `knapsackId`(不是 `goodsId`)
        static let sendKnapsack = "goods/goods/giveKnapsackGift"
    }

    // MARK: - 充值 / 钱包
    enum Recharge {
        /// 充值档位(Android `queryRechargeMenu`)
        static let menu = "recharge/queryRechargeMenu"
        /// 支付宝(仅 Android 可用;iOS 必须走 IAP,接口级关闭)
        static let aliPay = "recharge/aliPay"
        static let wxPay = "recharge/wxPay"
        /// 苹果内购凭证校验 —— 后端已实现,见 `RestRechargeController.applePay`
        static let iapVerify = "recharge/applePay"
    }

    enum Wallet {
        /// 消费明细 / 金币流水 → 参数 `inOut` / `monthDay`(无分页)
        static let integralBill = "bill/integralBill/integralList"
        /// 星钻流水 → 参数 `inOut` / `monthDay`
        static let diamondTwoBill = "bill/integralBill/diamondTwoList"
        /// 提现记录
        static let withdrawList = "user/userWithdraw/withdrawList"
        /// 提现申请
        static let applyWithdraw = "user/userWithdraw/applyWithdraw"
    }

    // MARK: - 动态 / 广场
    //
    // ⚠️ 后端**没有点赞的 add 接口**,只有 `dynamicPraise/delete`。
    // 点赞数据可能由别的模块写入,待确认后再补;在确认前不要实现点赞交互。
    enum Dynamic {
        static let list = "dynamic/dynamic/list"
        static let detail = "dynamic/dynamic/queryById"
        static let publish = "dynamic/dynamic/save"
        static let remove = "dynamic/dynamic/remove"
        /// 点赞(`dynamic/dynamicPraise/add`,GET,`dynamicId`)
        static let like = "dynamic/dynamicPraise/add"
        /// 取消点赞(`dynamic/dynamicPraise/delete`)
        static let unlike = "dynamic/dynamicPraise/delete"
        static let comments = "dynamic/dynamicComment/list"
        static let comment = "dynamic/dynamicComment/writeComment"
        /// 评论回复分页列表 → `commentId` / `pageNum` / `pageSize`
        static let commentReplies = "dynamic/dynamicComment/queryCommentReply"
        /// 写回复 → `commentId` / `content`
        static let writeReply = "dynamic/dynamicComment/writeReply"
    }

    // MARK: - 商品 / 装扮
    enum Goods {
        /// 我的装扮中心(已拥有 + 穿戴状态)
        static let myDressCenter = "goods/goods/myDressCenter"
        /// 穿戴
        static let wear = "goods/goods/wearGoods"
        /// 脱下
        static let unwear = "goods/goods/unWearGoods"
        /// 商城首页
        static let home = "goods/goods/goodsHome"
        /// 购买
        static let buy = "goods/goods/buyGoods"
        /// 购买并赠送
        static let buyAndSend = "goods/goods/buyAndSendGoods"
    }

    // MARK: - 排行榜
    enum Ranking {
        /// 用户榜 → `type`(榜单类型)/ `kind`(周期)/ `weekKind`
        static let users = "ranking/ranking/userRankList"
        /// 房间榜 → `type` / `kind` / `directId`
        static let room = "ranking/ranking/directRankList"
        /// 公会榜 → `kind`
        static let guild = "ranking/ranking/unionRankList"
        /// 小时榜 → `type`
        static let hourly = "ranking/rankingHour/epicycleRankList"
        /// 上期小时榜 → `type`
        static let lastHourly = "ranking/rankingHour/lastEpicycleRankList"
    }

    // MARK: - 等级 / 爵位
    //
    // ⚠️ 后端只提供「我的等级」,**没有等级全表的客户端接口**。
    // 所以等级页只能显示当前等级,画不出完整档位表。
    // 需要全表时要后端补接口,或者放进 `config/queryConfig` 下发。
    enum Level {
        /// 我的财富等级
        static let myWealth = "level/levelWealth/myWealthLevel"
        /// 我的魅力等级
        static let myCharm = "level/levelCharm/myCharmLevel"
        /// 我的爵位(含可购买列表)
        static let myPeerage = "level/levelPeerage/myPeerageBuy"
    }

    // MARK: - 公会 / 家族
    enum Guild {
        /// 公会列表
        static let list = "union/union/unionList"
        /// 公会详情
        static let detail = "union/union/detail"
        /// 创建公会
        static let create = "union/union/add"
        /// 申请中的详情(审核进度)
        static let applyDetail = "union/union/applyDetail"
        /// 修改简介 → `unionId` / `intro`
        static let updateIntro = "union/union/setIntro"
        /// 设置头像 → `unionId` / `avatar`
        static let setAvatar = "union/union/setAvatar"
        /// 是否允许加入 → `unionId` / `isJoin`
        static let setIsJoin = "union/union/setIsJoin"
        // 注意:后端**没有转让公会的客户端接口**(只有后台管理端),所以不声明。
        /// 公会成员 → `union/unionUser/unionUserList`(不是 `union/union/...`)
        static let members = "union/unionUser/unionUserList"
        /// 加入申请
        static let joinApply = "union/unionUser/joinUnionApply"
        /// 加入申请列表(公会管理端)
        static let joinRequests = "union/unionUser/joinUserList"
        /// 审批加入申请
        static let handleJoin = "union/unionUser/unionHandle"
        /// 退会申请列表
        static let exitRequests = "union/unionUserExit/outUserList"
        /// 审批退会申请
        static let handleExit = "union/unionUserExit/unionExitHandle"
        /// 申请退会
        static let exitApply = "union/unionUserExit/outUnionApply"
        /// 强制退会(会长踢人)
        static let forceExit = "union/unionUserExit/outUnionForce"
        /// 移除成员
        static let removeMember = "union/unionUser/deleteUnionUser"
        /// 待审批加入申请数
        static let applyCount = "union/unionUser/applyCount"
        /// 邀请加入
        static let invite = "union/unionUser/inviteJoinUnion"
        /// 公会流水 → `unionId` / `type` / `dateType`(没有独立的 income 接口)
        static let records = "union/union/unionRecordList"
        /// 公会房间 → `unionId`
        static let rooms = "union/union/unionRoomList"
        /// 管理员列表 → `pageNum` / `pageSize` / `unionId`
        static let managers = "union/unionUser/unionManagerList"
        /// 设为管理员 → `unionId` / `toUserId`
        static let setManager = "union/unionUser/setManager"
        /// 取消管理员 → `unionId` / `toUserId`
        static let cancelManager = "union/unionUser/cancelManager"
    }

    // MARK: - 消息
    //
    // 注意:**没有「会话列表」接口**。私信会话由腾讯 IM 的会话列表提供,
    // App 端只暴露系统消息与互动消息两个 HTTP 接口。
    enum Message {
        /// 系统消息 → 参数 `msgType`
        static let systemList = "message/systemList"
        /// 互动消息(点赞/评论/关注)
        static let interactionList = "message/interactMessageList"
        /// 未读统计
        static let unread = "message/systemDetails"
        /// 全部已读
        static let readAll = "message/readAll"
    }
}
