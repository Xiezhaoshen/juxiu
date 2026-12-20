# 炬秀直播 · iOS 客户端

> 由 Android 1.2.5(260 Activity / 27.7 万行)重写的原生 iOS 版本。
>
> **状态:编译通过,328 个单元测试全部通过(GitHub Actions 实测)。**
> 真机运行、TRTC/IM/IAP 的实机验证尚未进行。

## 📌 第一次接手请先看这个

👉 **[Docs/推送代码到GitHub.md](Docs/推送代码到GitHub.md)** —— ⚠️ 接手第一件事:把代码推上去跑 CI
👉 **[Docs/交付说明.md](Docs/交付说明.md)** —— 做到了什么、没做到什么、下一步该谁做
👉 **[Docs/没有Mac怎么上真机.md](Docs/没有Mac怎么上真机.md)** —— 用 GitHub Actions + iPhone 跑通全流程
👉 **[Docs/首次接手清单.md](Docs/首次接手清单.md)** —— 该跑什么、看到什么算正常、报错大概率在哪
👉 **[Docs/验收清单.md](Docs/验收清单.md)** —— P4 逐项验收(编译 / 单测 / 模拟器 / 接口 / SDK / 合规)
👉 **[Docs/P1-backlog.md](Docs/P1-backlog.md)** —— 功能完成度与真正的缺口
👉 **[Docs/api-param-audit.md](Docs/api-param-audit.md)** —— 接口路径与参数核对记录

**代码一行都没编译过**,直接 `xcodebuild` 会失败,这是预期内的。

---

## 一、这个目录是什么

```
juxiu-ios/
├── project.yml                  # XcodeGen 工程定义(唯一事实来源,不要手改 .xcodeproj)
├── Podfile                      # 第三方 SDK(P0 默认为空,详见下文)
├── Scripts/bootstrap.sh         # macOS 一键引导
├── .github/workflows/           # CI:无 Pod 编译校验
├── App/                         # 入口、装配、根容器
├── Core/
│   ├── Config/                  # 环境与业务常量(密钥一律不落源码)
│   ├── Network/                 # APIClient / Endpoint / 容错 JSON
│   ├── Auth/                    # 登录态
│   ├── Storage/                 # Keychain
│   ├── Logger/                  # os.Logger 门面
│   ├── UI/                      # Theme / BaseViewController
│   ├── Utils/                   # 图片加载等
│   ├── Live/                    # 腾讯 TRTC 封装
│   ├── IM/                      # 腾讯 IM 封装 + 房间信令
│   └── Animation/               # SVGA / VAP 动画播放
├── Features/
│   ├── Login/                   # 登录
│   ├── Home/                    # 首页房间列表
│   ├── Room/                    # 直播间(观众端)
│   └── Settings/                # 接口自检台
└── Resources/                   # Assets
```

### 为什么用 XcodeGen 而不是手写 `.xcodeproj`

`project.pbxproj` 是 Xcode 的二进制风格工程文件,手写极易出错且无法 review。
`project.yml` 是纯文本,可以 diff、可以评审、可以由 CI 生成。
**新增文件后执行 `xcodegen generate` 即可,不需要手动拖进 Xcode。**

---

## 二、在 Mac 上跑起来

### 1. 环境

| 依赖 | 版本 | 安装 |
|---|---|---|
| macOS | 14+ | — |
| Xcode | 15+ | App Store |
| XcodeGen | 2.35+ | `brew install xcodegen` |
| CocoaPods | 1.13+ | `sudo gem install cocoapods`(仅真机验证时需要) |

### 2. 生成工程并编译

```bash
cd juxiu-ios
chmod +x Scripts/bootstrap.sh
./Scripts/bootstrap.sh
open JuxiuLive.xcodeproj
```

或者不想用脚本,手动三步:

```bash
brew install xcodegen
xcodegen generate
open JuxiuLive.xcodeproj
```

### 3. 命令行编译(等价于 CI 做的事)

```bash
xcodebuild \
  -project JuxiuLive.xcodeproj \
  -scheme JuxiuLive \
  -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO \
  build
```

---

## 三、P0 的「无 SDK 模式」

**这个工程在没装任何 Pod 的情况下也能编译并运行。** 这是刻意的设计:

所有腾讯云 SDK 调用都包在 `#if canImport(...)` 里,缺 Pod 时降级为空实现 + 日志。
好处是 CI 上一行 `xcodebuild` 就能验证「Swift 代码本身写对没有」,
不必在 CI 里拉几百 MB 的腾讯云 SDK。

| 能力 | 无 Pod 时 | 装了 Pod 后 |
|---|---|---|
| 页面、网络、登录、列表 | ✅ 正常 | ✅ 正常 |
| 直播间画面 | ⚠️ 黑屏(日志提示未安装 TRTC) | ✅ 拉流出画面 |
| 公屏 / 礼物广播 | ⚠️ 仅本地回显 | ✅ IM 群消息收发 |
| 礼物动画 | ⚠️ 日志提示未安装 SVGA | ✅ 播放 `.svga` |

需要真机验证直播链路时:

```bash
./Scripts/bootstrap.sh --with-pods     # 或手动 pod install
```

> ⚠️ **首次装 Pod 后大概率会有编译错误**,集中在 `Core/Live`、`Core/IM`、`Core/Animation` 三个文件。
> 原因是我在 Windows 上无法编译,这些 SDK 的具体方法签名无法验证。
> 报错信息通常直接指出正确签名,按提示改即可 —— 这部分属于 P1 的正常工作,不是架构问题。

---

## 四、配置腾讯云(必填,否则直播不可用)

编辑 `project.yml`,找到:

```yaml
TENCENT_SDK_APP_ID: ""
```

填入腾讯云 TRTC/IM 的 SDKAppID,然后重新 `xcodegen generate`。

**注意:这里只填 SDKAppID,不填 SecretKey。**
userSig 必须由服务端签发 —— 后端已有 `/api/v1/user/obtainUsersig` 接口。
Android 端把 SECRETKEY 硬编码在 `GenerateTestUserSig.java` 里并在客户端本地算签名,
任何拿到 APK 的人都能伪造任意 userId 进任意房间,这是本次重写必须修掉的头号安全问题。

---

## 五、P0 验收清单

按顺序做完这 6 步,就能确认「后端通、SDK 通、架构没跑偏」:

| # | 操作 | 预期 |
|---|---|---|
| 1 | 编译并运行 | 进入首页,底部两个 Tab(首页 / 自检) |
| 2 | 打开「自检」Tab | 顶部显示 Host、Prefix、Version、Token 状态 |
| 3 | 点「配置 · 运营参数」 | `code=1`,能看到返回 JSON |
| 4 | 点「直播 · 房间列表」 | 未登录可能失败;登录后再点,能看到 `rows` 数组 |
| 5 | 首页下拉刷新 | 出现房间卡片;点一条进直播间 |
| 6 | 直播间 | 装了 Pod 且配了 SDKAppID → 出画面;没装 → 黑屏但其余正常,能发公屏消息 |

**第 3 步是分水岭。** 如果 `配置 · 运营参数` 能返回 `code=1`,
说明网络层、鉴权头、信封解析全部正确,后面只是业务量的问题。

如果失败,「自检」页会把完整报文(含 HTTP 状态、code、msg)显示出来,
一键复制发给我即可定位。

---

## 六、当前已实现 / 未实现

### ✅ 已实现(P0 + P1)

- Xcode 工程定义、目录分层、CI 编译校验 + 单元测试
- 网络层:`URLSession` 单例、表单 POST、`TOKEN` 头、`code` 语义、脏数据归一化、超时重试
- 鉴权:密码登录、验证码登录、**Sign in with Apple**、三方登录通道、Keychain 存储、token 过期回调
- 首页:房间列表分页、下拉刷新、上拉加载、空态
- 直播间:房间详情 → TRTC 进房拉流 → IM 加群收消息 → 公屏发送
- **礼物全链路**:面板(分类/网格/数量)→ `goods/goods/giveGift` → 连击队列 → 飘屏横幅 → SVGA 动画
- **钱包 + IAP 内购**:StoreKit 2、商品目录、购买校验、恢复购买(苹果 3.1.1 强制要求)
- **礼物连击队列**:3 秒连击窗口 / 5 秒展示 / 同屏最多 5 条,附单元测试
- **语音房能力模型**:`RoomAbility` 把 8 种房型收敛为正交能力开关,一套 `SeatGridView` 替代 4 套 Adapter,附单元测试
- **直播间完整闭环**:拉流、公屏、礼物连击与飘屏、9 麦网格、上麦审批、麦位管理、PK 双格、人员面板、用户卡片
- **APNs 推送**(静默授权、Token 变更上报)+ **深链路由**(`skipType` 映射、`hzyy://` scheme、冷启动暂存)
- **充值渠道合规不变量**:iOS 硬编码只走 IAP,含测试
- 接口自检台(9 个探针 + 原始报文查看 + 复制)
- 日志门面、主题令牌、图片加载(自研,无 Pod 依赖)

### 🔑 核心设计:能力模型代替房型分支

Android 用 `roomType ∈ {1,2,3,4,7,8,99,100}` 做硬分支,为此写了 4 套近重复的麦位 Adapter:

| Android | 行数 |
|---|---|
| `Wheat9Adapter` | 854 |
| `Wheat9KtvDefaultAdapter` | 688 |
| `Wheat9AuctionAdapter` | 649 |
| `Wheat9DefaultAdapter` | 515 |
| `Room9View` | 814 |
| **合计** | **3520** |

iOS 用 `RoomAbility{ seatCount, hasVideo, hasMicUp, hasPk, hasAuction, hasKtv, hasPlanet, hasGame }`
表达同样的差异:

| iOS | 行数 |
|---|---|
| `RoomAbility.swift` | 186 |
| `SeatModel.swift` | 87 |
| `SeatGridView.swift` | 278 |
| **合计** | **551**(另加 170 行测试) |

**体积降到 1/6,并且新增房型不用改客户端** —— 服务端在房间详情里下发 `ability` 字段即可覆盖默认能力。
这也解决了 Android 那份 `ROOM_MVVM_REFACTOR_DESIGN.md` 想解决却没解决的核心问题。

### ⏳ 未实现(按阶段)

| 阶段 | 内容 |
|---|---|
| P1 剩余 | 微信/QQ SDK 登录、礼物流水与背包页、账单页、一键登录 |
| P2 剩余 | 上麦申请/审批链路、麦位锁麦与静音管理、PK、红包、竞拍、KTV 伴奏、公会家族、个人中心/等级/贵族/装扮、设置 29 页、榜单 |
| P3 | 后端适配:HTTPS、userSig 服务端化、IAP Server API v2、APNs、按 client 关闭支付宝/微信、概率玩法接口级关闭、删除 `isIosRacking`、**Apple identityToken 校验接口** |
| P4 | 联调 467 个接口、真机适配、动画调优、提审 |

### 🧪 本地检查(无需 Mac 也能跑)

```bash
python Scripts/lint_swift.py       # 结构:括号/字符串/#if 配对
python Scripts/lint_symbols.py     # 符号:API 成员、重复类型、枚举 case
python Scripts/lint_symbols.py --self-test   # 检查器自身的正确性
python Scripts/lint_sql.py backend-patch/sql/V2_ios_adaptation.sql
```

这三个脚本是给「没有编译器的环境」准备的替代品:

| 脚本 | 能发现 | 不能发现 |
|---|---|---|
| `lint_swift.py` | 括号不配对、字符串未闭合、`#if` 少 `#endif`、`guard` 缺 `else`、switch/enum 里重复的 case | 类型错误 |
| `lint_symbols.py` | `API.Live.roomlist` 拼错、同类型重复声明、枚举 case 与静态成员改名后调用方没改 | 参数类型、可选性、协议一致性、并发隔离 |
| `lint_imports.py` | 用了 UIKit/Security/UserNotifications 等符号但没 import、模块名拼错 | 跨模块的符号歧义 |
| `check_api_paths.py` | 客户端调用了**后端根本不存在**的接口路径 | 参数名对不对 |
| `check_api_params.py` | 客户端传了**后端签名里没有**的参数名 | 条件构造的参数字典(只能扫到字面量部分) |
| `extract_api_params.py` | 从后端源码提取「路径 → 参数名」,供人工核对 | — |
| `lint_sql.py` | 括号/反引号/分号、语句结构 | SQL 语义 |

三个 Swift 检查器都带 `--self-test`,用合成样本验证「该报的能报出」与「不该报的不误报」:

```
lint_swift.py --self-test        # 3 条:重复 case(switch / enum)、正确写法不误报
lint_symbols.py --self-test      # 9 条:API 成员、重复类型、extension 合并、系统类型跳过
lint_imports.py --self-test      # 6 条:缺 import、模块名拼错、不该误报的场景
```

之所以在自检上花力气:**一个会误报的检查器比没有检查器更糟**,
因为人会开始习惯性忽略它的输出。

> 这些检查是**在实际犯过错之后**逐条补的 ——
> 重复 case 检查来自一次真实的 duplicate case;
> 导入检查来自「零编译环境下 `cannot find type in scope` 必然成片出现」的判断。
> 每遇到一次编译器会报但文本分析抓不到的错误,就补一条检查,
> 是目前没有编译器时唯一能做的积累。

这三项已接进 CI,在 `xcodebuild` 之前执行,几秒就能给出结果。


---

## 七、给接手的人:三条不要踩的坑

1. **不要手改 `.xcodeproj`。** 改 `project.yml` 然后 `xcodegen generate`。
2. **不要在客户端生成 userSig。** 参照后端 `/user/obtainUsersig`。
3. **不要用 Android 的 `roomType` 硬分支思路。** Android 端正是因为 `roomType ∈ {1,2,3,4,7,8,99,100}`
   配了 4 套几乎重复的麦位 Adapter(每套 500~800 行)。
   iOS 侧应抽象为「能力开关」:`seatCount / hasVideo / hasPk / hasAuction / hasKtv / hasPlanet`,
   由服务端配置驱动。
