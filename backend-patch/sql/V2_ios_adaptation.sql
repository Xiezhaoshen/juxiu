-- =============================================================================
-- 炬秀直播 · iOS 适配数据库变更
--
-- 目标库:huazhou(MySQL 8.0)
-- 执行顺序:先跑「第 0 节 前置检查」,确认无阻断再执行后续。
-- 全部语句幂等,可重复执行。
--
-- ⚠️ 本文件只做「新增」,不删除任何列/表。
--    涉及既有表的索引变更放在第 4 节,并附前置检查 ——
--    如果检查发现重复数据,必须先清洗再加唯一索引,否则会锁表失败。
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 0. 前置检查(只读,不改数据)
-- -----------------------------------------------------------------------------

-- 0.1 zb_user_recharge.order_no 是否有重复?加唯一索引前必须为空结果。
--     (这一列现在没有唯一约束,支付回调重复入账的直接原因)
SELECT order_no, COUNT(*) AS cnt
FROM zb_user_recharge
WHERE order_no IS NOT NULL AND order_no <> ''
GROUP BY order_no
HAVING cnt > 1;

-- 0.2 zb_user_recharge 金额字段是 double,统计一下小数位是否超出 2 位
SELECT COUNT(*) AS bad_precision
FROM zb_user_recharge
WHERE recharge_money <> ROUND(recharge_money, 2);

-- 0.3 一个大表确认(加索引前评估锁表时间)
SELECT table_name, table_rows
FROM information_schema.tables
WHERE table_schema = DATABASE()
  AND table_name IN ('zb_user', 'zb_goods_donate', 'zb_diamond_bill',
                     'zb_integral_bill', 'zb_user_recharge', 'zb_direct_wheat');


-- -----------------------------------------------------------------------------
-- 1. 苹果内购交易表
--
-- 为什么必须建这张表:
--   现在 `RechargeServiceImpl.applePay` 只靠 `zb_user_recharge.out_trade_no` 判重,
--   而这一列**没有唯一索引**。苹果的 `Transaction.updates` 会重复投递同一笔交易,
--   服务端又是「查到已处理才抛异常」的写法,并发下两次请求都会通过检查 → 重复发货。
--
--   这张表用 `transaction_id` 唯一索引做幂等闸门,并保存原始 JWS 便于对账与退款回滚。
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `zb_apple_transaction` (
  `id`                       varchar(32)  NOT NULL                COMMENT '主键',
  `user_id`                  varchar(32)  NOT NULL                COMMENT '用户ID',
  `transaction_id`           varchar(64)  NOT NULL                COMMENT '苹果交易ID(App Store Server API 的 transactionId)',
  `original_transaction_id`  varchar(64)           DEFAULT NULL   COMMENT '原始交易ID(订阅/恢复购买用)',
  `product_id`               varchar(128) NOT NULL                COMMENT '苹果商品ID,对应 zb_user_recharge_menu.product_id',
  `bundle_id`                varchar(128)          DEFAULT NULL   COMMENT 'bundle id,必须与客户端一致',
  `environment`              varchar(16)           DEFAULT 'Production' COMMENT 'Production/Sandbox',
  `price_milli`              bigint                DEFAULT NULL   COMMENT '成交价(千分之一单位,苹果返回的是整数)',
  `currency`                 varchar(8)            DEFAULT 'CNY'  COMMENT '币种',
  `purchase_time`            datetime              DEFAULT NULL   COMMENT '购买时间',
  `expires_time`             datetime              DEFAULT NULL   COMMENT '订阅到期时间(非订阅为空)',
  `status`                   tinyint(2)   NOT NULL DEFAULT 1      COMMENT '1已发货 2已退款 3待处理',
  `granted_gold`             decimal(20,2)         DEFAULT NULL   COMMENT '实际发放金币数',
  `raw_jws`                  longtext                                  COMMENT '原始 JWS,审计与对账用',
  `client_ip`                varchar(64)           DEFAULT NULL   COMMENT '客户端IP',
  `create_time`              datetime              DEFAULT NULL   COMMENT '创建时间',
  `update_time`              datetime              DEFAULT NULL   COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_transaction_id` (`transaction_id`),
  KEY `idx_user_time` (`user_id`, `create_time`),
  KEY `idx_original` (`original_transaction_id`),
  KEY `idx_product` (`product_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 ROW_FORMAT=DYNAMIC
  COMMENT='苹果内购交易(IAP 幂等闸门)';


-- -----------------------------------------------------------------------------
-- 2. 设备与推送
--
-- 现在只有 `zb_user.cid`(极光 CID),iOS 走 APNs 需要 Token,
-- 且一台设备可能先后登录多个账号,挂在用户表上会互相覆盖。
-- 拆成独立表后可以做到「一设备多账号」与「一账号多设备」。
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `zb_user_device` (
  `id`             varchar(32)  NOT NULL,
  `user_id`        varchar(32)           DEFAULT NULL COMMENT '当前登录用户,未登录为空',
  `platform`       varchar(16)  NOT NULL             COMMENT 'ios / android / harmony',
  `push_provider`  varchar(16)           DEFAULT NULL COMMENT 'apns / jpush / getui',
  `push_token`     varchar(255) NOT NULL             COMMENT 'APNs device token 或极光 CID',
  `voip_token`     varchar(255)          DEFAULT NULL COMMENT 'PushKit VoIP token(语音房呼入)',
  `device_model`   varchar(64)           DEFAULT NULL COMMENT '机型,iPhone15,2',
  `os_version`     varchar(32)           DEFAULT NULL COMMENT '系统版本',
  `app_version`    varchar(32)           DEFAULT NULL COMMENT 'App 版本',
  `bundle_id`      varchar(128)          DEFAULT NULL COMMENT '包名',
  `enabled`        tinyint(1)   NOT NULL DEFAULT 1    COMMENT '1启用 0失效(卸载/Token 失效)',
  `last_active_at` datetime              DEFAULT NULL COMMENT '最后活跃时间',
  `create_time`    datetime              DEFAULT NULL,
  `update_time`    datetime              DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_platform_token` (`platform`, `push_token`),
  KEY `idx_user` (`user_id`),
  KEY `idx_active` (`enabled`, `last_active_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 ROW_FORMAT=DYNAMIC
  COMMENT='设备与推送 Token';


-- -----------------------------------------------------------------------------
-- 3. 客户端合规配置
--
-- 现有做法:审核期靠 `isIosRacking` + `UserMapper.xml` 里硬编码用户 ID 白名单,
-- 再由客户端按版本号运行时隐藏充值入口。
-- 这是 App Store 2.3.1(隐藏功能)/ 3.1.1(规避内购)的红线,必须整体废掉。
--
-- 替代方案:平台 + 版本区间 → 功能开关。差异只允许出现在
-- 「不同区域/不同版本的上架能力」,不允许出现「审核期藏起来的功能」。
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `zb_client_config` (
  `id`            varchar(32)  NOT NULL,
  `platform`      varchar(16)  NOT NULL             COMMENT 'ios / android / harmony',
  `bundle_id`     varchar(128)          DEFAULT NULL COMMENT '包名,iOS 用于区分马甲包',
  `min_version`   varchar(32)           DEFAULT NULL COMMENT '生效起始版本(含),空表示不限',
  `max_version`   varchar(32)           DEFAULT NULL COMMENT '生效截止版本(含),空表示不限',
  `region`        varchar(16)           DEFAULT '*'  COMMENT '地区,CN/US/* 等',
  `feature_key`   varchar(64)  NOT NULL             COMMENT '能力键,如 iap_enabled / game_enabled',
  `feature_value` text                               COMMENT '取值,JSON 或标量字符串',
  `remark`        varchar(255)          DEFAULT NULL COMMENT '备注,写清为什么要这样配',
  `enabled`       tinyint(1)   NOT NULL DEFAULT 1,
  `create_time`   datetime              DEFAULT NULL,
  `update_time`   datetime              DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_scope_key` (`platform`, `bundle_id`, `region`, `feature_key`),
  KEY `idx_platform` (`platform`, `enabled`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 ROW_FORMAT=DYNAMIC
  COMMENT='客户端能力开关(替代 isIosRacking)';

-- 初始数据:iOS 上必须关闭的能力。
-- 这些不是「审核期隐藏」,而是**永久不提供** —— 与 Android 的功能差异是产品决策。
INSERT INTO `zb_client_config`
  (`id`, `platform`, `bundle_id`, `min_version`, `max_version`, `region`, `feature_key`, `feature_value`, `remark`, `enabled`, `create_time`)
VALUES
  ('cc_ios_game',     'ios', NULL, NULL, NULL, '*', 'game_enabled',         '0', 'iOS 不提供概率玩法(App Store 5.3 赌博)', 1, NOW()),
  ('cc_ios_thirdpay', 'ios', NULL, NULL, NULL, '*', 'third_party_pay',      '0', 'iOS 禁止支付宝/微信购买虚拟币(3.1.1)', 1, NOW()),
  ('cc_ios_iap',      'ios', NULL, NULL, NULL, '*', 'iap_enabled',          '1', 'iOS 充值唯一通道', 1, NOW()),
  ('cc_ios_lottery',  'ios', NULL, NULL, NULL, '*', 'lottery_enabled',      '0', 'iOS 不提供转盘/盲盒/福袋', 1, NOW())
ON DUPLICATE KEY UPDATE `update_time` = NOW();


-- -----------------------------------------------------------------------------
-- 4. 既有表索引(逐条执行,每条前确认前置检查已通过)
-- -----------------------------------------------------------------------------

-- 4.1 支付回调幂等的关键:order_no 唯一。
--     注意:唯一索引允许多个 NULL,所以历史空单不会被卡住。
--     若第 0.1 节查出重复,先清洗再执行。
-- ALTER TABLE `zb_user_recharge`
--   ADD UNIQUE KEY `uk_order_no` (`order_no`);

-- 4.2 用户表:登录与搜索是全表扫描重灾区(手机号/靓号/邀请码三列均无索引)
-- ALTER TABLE `zb_user`
--   ADD KEY `idx_mobile`     (`mobile`),
--   ADD KEY `idx_show_id`    (`show_id`),
--   ADD KEY `idx_invite_code`(`invite_code`);

-- 4.3 送礼记录 2427 行且零索引,「我的礼物墙」「收到礼物」都会全表扫
-- ALTER TABLE `zb_goods_donate`
--   ADD KEY `idx_user_time`         (`user_id`, `create_time`),
--   ADD KEY `idx_receive_user_time` (`receive_user_id`, `create_time`);

-- 4.4 流水表按时间倒序分页,但 create_time 无索引
-- ALTER TABLE `zb_integral_bill`
--   ADD KEY `idx_user_time` (`user_id`, `create_time`);

-- 4.5 麦位表(342 行)无主键,也没有可用索引
-- ALTER TABLE `zb_direct_wheat`
--   ADD PRIMARY KEY (`id`),
--   ADD KEY `idx_direct` (`direct_id`);


-- -----------------------------------------------------------------------------
-- 5. 清理(执行前请先备份)
-- -----------------------------------------------------------------------------

-- 5.1 废弃审核包白名单标记。
--     代码侧同时要删掉 `UserMapper.xml` 里硬编码的用户 ID 与 `RestVersionController` 的置位。
-- UPDATE `zb_user` SET `is_ios_racking` = 0 WHERE `is_ios_racking` = 1;

-- 5.2 `app_version` 里那条 iOS 脏数据(url = "操作失败")会导致强制更新逻辑失效
-- SELECT * FROM `app_version` WHERE `type` = 2;
