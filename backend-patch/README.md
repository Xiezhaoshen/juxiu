# backend-patch · 后端 iOS 适配补丁包

> **这个目录不含任何可执行程序,也不会修改 `后台源码`。**
> 它是一个「待合并的改动清单 + 数据库变更脚本」,由后端同学 review 后再落地。

## 为什么做成独立的补丁包

原始后端源码在 `D:\mu\化州源码 (2)\化州源码 (2)\化州源码\后台源码`,
那是**生产环境正在运行的代码**。直接改它有三个问题:

1. 没有版本控制(这份源码没有 `.git`),改了无法回滚、无法对比
2. 我无法编译验证 Java 改动,直接改容易留下编译不过的代码
3. 其中 8 处 `if(1==1)` 里有 3 处是**有意为之**(见 PATCHES.md 第零节),盲改会出错

所以我把它拆成三种粒度的产物:

| 产物 | 风险 | 说明 |
|---|---|---|
| `sql/V2_ios_adaptation.sql` | 低 | 只新增表/索引,不删不改既有列,幂等可重跑 |
| `PATCHES.md` | 低 | 精确到行号的改动说明,附「为什么」与「影响面」 |
| *(暂未提供)* Java 源文件 | 高 | 需要能编译验证的环境,建议后端同学按 PATCHES.md 自行实现 |

## 文件

```
backend-patch/
├── README.md                        # 本文件
├── PATCHES.md                       # ⭐ 改动清单(先看这个)
└── sql/
    └── V2_ios_adaptation.sql        # 建表 + 索引 + 前置检查
```

## 怎么用

### 1. 先读 `PATCHES.md`

按 P0 → P1 → P2 的顺序。PATCHES.md 最后给了 4 周的执行排期建议。

**特别提醒**:文件第零节列了 8 处 `if(1==1)`,其中只有 4 处是真问题。
剩下 4 处里 `COSClientUtils:72`(封面 URL 拼接)和 `RestUserController:286`(关闭靓号密码登录)
是**有意为之**,删了反而引入新问题。

### 2. 数据库变更

```bash
# 备份
mysqldump -h <host> -u root -p huazhou > huazhou_backup_$(date +%Y%m%d).sql

# 先跑第 0 节的前置检查,确认 order_no 无重复
mysql -h <host> -u root -p huazhou < sql/V2_ios_adaptation.sql
```

脚本第 4 节的 `ALTER TABLE ... ADD KEY` 全部是**注释状态**,
需要逐条评估锁表时间后手动放开 —— 生产库上直接跑 DDL 可能造成秒级到分钟级阻塞。

### 3. Java 改动

`PATCHES.md` 里每条都给了「现状代码 → 建议改动」。
建议在本机先 `git init` 再改,至少能 `git diff` 回看。

## 本次补丁解决的三个问题

| 问题 | 影响 | 对应条目 |
|---|---|---|
| 任意人可免费获得金币 / 免费 1v1 通话 / 任意账号被接管 | 直接资损与安全 | 1.1 / 1.2 / 1.4 |
| iOS 上架必被拒的三条红线 | 无法发布 | 2.1 / 2.2 / 2.3 |
| iOS 收不到推送、收据可伪造 | 功能缺失 | 3.1 / 3.2 |

## 不在本补丁范围内(需要单独决策)

- **HTTPS / 域名 / 备案**:属于运维与资质,不是代码改动。目前后端是裸 HTTP,ATS 会直接拒绝。
- **《网络文化经营许可证》等资质**:决定中国区能不能上架。没资质的话,2.2 / 2.3 / 3.2 的优先级要重排。
- **服务拆分、对账体系、监控告警**:属于长期治理,不在「让 iOS 能上线」的最小集里。

---

## 与 iOS 客户端的对应关系

补丁包和客户端是成对设计的,改完这两边要能对上:

| 后端改动 | 客户端对应位置 |
|---|---|
| IAP 校验加固 | `Core/Payment/PaymentService.swift`(同时上报 `receipt` 与 `receiptType=jws`) |
| 支付按 client 关闭 | `Features/Wallet/*`(只有内购入口,无支付宝/微信) |
| `zb_client_config` 替代 `isIosRacking` | 待接入:`Core/Config/` 增加 `ClientConfigService` |
| APNs | `Core/Auth/LoginService.swift` 的 `DeviceInfo.pushId`(现为占位,接 APNs 后替换) |
| userSig 服务端签发 | `Core/Storage/TokenStore.swift` + `Core/Auth/LoginService.refreshUserSig()` |
| 房间能力下发 `ability` | `Features/VoiceRoom/RoomAbility.swift`(已支持 `serverOverrides`) |
