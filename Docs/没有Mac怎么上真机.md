# 没有 Mac,怎么把 App 装到 iPhone 上

> 结论:**iPhone + GitHub Actions 足够**,不需要买 Mac。
> 手机只是「运行端」,「构建端」由 CI 扮演。

---

## 一、先明确边界

| 事项 | 只有 iPhone | iPhone + CI | 必须 Mac |
|---|:--:|:--:|:--:|
| 安装并运行 App | ❌ 没有包 | ✅ | — |
| 测试功能、截图、看崩溃日志 | — | ✅ | — |
| 编译 Swift | ❌ | ✅ | — |
| 打包 `.ipa` | ❌ | ✅ | — |
| 代码签名 | ❌ | ✅ | — |
| **断点调试 / 视图层级检查器 / Instruments 性能分析** | ❌ | ❌ | ✅ |

也就是说:**要「跑起来看效果」,不需要 Mac;要「调 bug」,迟早需要一次 Mac。**

---

## 二、需要准备什么

### 2.1 必需

| 项 | 说明 | 花费 |
|---|---|---|
| Apple Developer Program | TestFlight 与真机分发的硬门槛 | **$99/年** |
| GitHub 账号 | 跑 CI | 免费 |
| 一台能上网的电脑 | 推代码、下载证书 | 已有 |

### 2.2 一次性配置(在 Windows 上就能做完)

需要四样东西:

1. **发布证书** `.p12`
2. **描述文件** `.mobileprovision`
3. **App Store Connect API Key** `.p8`
4. **Team ID**(开发者账号页面上有一串 10 位字符)

#### 生成证书(Windows + OpenSSL)

```powershell
# 1. 生成私钥与 CSR
openssl req -new -newkey rsa:2048 -nodes `
  -keyout ios_dist.key -out ios_dist.crt.csr `
  -subj "/emailAddress=你的邮箱/CN=你的名字/C=CN"

# 2. 打开 https://developer.apple.com/account/resources/certificates
#    选 Apple Distribution → 上传 ios_dist.crt.csr → 下载 distribution.cer

# 3. 合成 p12(密码自己设一个,后面要填进 GitHub secrets)
openssl x509 -in distribution.cer -inform DER -out distribution.pem -outform PEM
openssl pkcs12 -export -inkey ios_dist.key -in distribution.pem `
  -out distribution.p12 -passout pass:你的密码
```

#### 生成描述文件

1. 在 Apple 开发者后台 → Identifiers 建 App ID:`com.juxiu.live`
2. Devices 里加入你 iPhone 的 UDID
3. Profiles → 新建 **App Store** 或 **Ad Hoc** 描述文件,选中上面的证书
4. 下载 `.mobileprovision`

#### 生成 API Key

App Store Connect → Users and Access → Integrations → App Store Connect API → 创建 Key
(权限选 **App Manager**),记下 **Key ID** 与 **Issuer ID**,并下载 `.p8`(只能下一次)。

#### 转成 base64(填进 GitHub secrets 用)

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("distribution.p12")) | Set-Clipboard
[Convert]::ToBase64String([IO.File]::ReadAllBytes("profile.mobileprovision")) | Set-Clipboard
[Convert]::ToBase64String([IO.File]::ReadAllBytes("AuthKey_XXXX.p8")) | Set-Clipboard
```

### 2.3 填进 GitHub Secrets

仓库 → Settings → Secrets and variables → Actions → New repository secret:

| Secret 名 | 内容 |
|---|---|
| `IOS_DIST_CERT_P12_BASE64` | `distribution.p12` 的 base64 |
| `IOS_DIST_CERT_PASSWORD` | 上一步 `-passout pass:` 设的密码 |
| `IOS_PROVISIONING_PROFILE_BASE64` | `.mobileprovision` 的 base64 |
| `APPLE_TEAM_ID` | 10 位 Team ID |
| `ASC_KEY_ID` | API Key 的 Key ID |
| `ASC_ISSUER_ID` | API Key 的 Issuer ID |
| `ASC_KEY_P8_B64` | `.p8` 的 base64 |

### 2.4 改一处工程配置

`project.yml` 里:

```yaml
DEVELOPMENT_TEAM: "你的 Team ID"
```

然后提交。

---

## 三、跑起来

1. GitHub → Actions → **iOS CI** → **Run workflow**
2. 勾选 `upload_testflight`
3. 等 15-25 分钟
4. App Store Connect → TestFlight → 等构建处理完(几分钟)
5. iPhone 上装 **TestFlight** App,用同一 Apple ID 登录,安装测试版

---

## 四、如果不想用 TestFlight

TestFlight 需要等 Apple 处理,想更快可以用 **Ad Hoc**:

1. 描述文件类型选 **Ad Hoc**,并登记 iPhone 的 UDID
2. `ExportOptions.plist` 里 `method` 改成 `ad-hoc`
3. CI 产物里下载 `.ipa`
4. iPhone 用数据线连 Windows,用 **iMazing**(或 3uTools)把 ipa 装进去

> 注意:Ad Hoc 的包 90 天过期,且设备 UDID 必须事先登记。

---

## 五、这套方案的代价

| 项 | 代价 |
|---|---|
| Apple 开发者年费 | $99/年 |
| CI 构建时间 | macOS runner 10 倍计费,免费额度约 200 分钟/月;一次构建 15-25 分钟 → **每月约 8-12 次** |
| 调 bug 效率 | 没有断点,只能看日志与崩溃报告,改一轮要等 CI |
| 首次配置 | 证书那一套比较折腾,顺利 1 小时,踩坑 3 小时 |

**结论**:验证「能不能跑」完全够用;真正进入密集调试阶段,建议还是弄一台二手 Mac mini。
