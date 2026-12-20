# 推送代码到 GitHub

> **目标仓库**:<https://github.com/Xiezhaoshen/juxiu>
>
> **当前状态**:仓库已建好,但本机**还没装 git**,也还没做任何提交。
> 这篇文章是从零到 CI 跑通的完整步骤。

---

## 为什么需要你自己动手

本会话里 AI 的命令行**出口被沙箱拦了 HTTPS**,而且这台机器没装 git。

实测记录:

| 测试 | 结果 |
|---|---|
| `http://github.com` | ✅ 301 |
| `http://www.baidu.com` | ✅ 200 |
| `https://github.com` | ❌ TLS 握手时被切断 |
| `Test-NetConnection github.com:443` | ✅ TCP 通 |
| `git`(含常见安装路径) | ❌ 未安装 |

也就是说:**你的浏览器能上网 ≠ 我的命令行能上网**。推送只能你来。

---

## 第 1 步:装 Git(约 10 分钟)

用**浏览器**打开 <https://git-scm.com/download/win>,下载 **64-bit Git for Windows Setup**,一路默认「下一步」。

装完 **关闭所有终端窗口,重新打开**(PATH 才会生效)。

验证:

```powershell
git --version
```

---

## 第 2 步:双击运行

项目根目录下有一个:

```
推送到GitHub.cmd
```

**双击它**。脚本会自动:

1. 检查 git
2. 清理 `__pycache__` / `build` / `Pods` 等产物
3. 扫描明文密钥(命中会停下来让你确认)
4. `git init` → `add` → `commit`
5. 推送到 `https://github.com/Xiezhaoshen/juxiu.git`

### 认证提示

push 时会弹窗要求登录。GitHub **早已不支持密码**,请用 **Personal Access Token**:

1. 打开 <https://github.com/settings/tokens>
2. **Generate new token (classic)**
3. 勾选 **repo** 权限
4. 生成后**立刻复制**(只显示一次)
5. 在密码输入框粘贴

> 也可以用 GitHub Desktop 完成推送,效果一样,CI 照样会跑。

---

## 第 3 步:看 CI 结果

推上去后自动触发 `iOS CI`:

<https://github.com/Xiezhaoshen/juxiu/actions>

三个 job:

| Job | 跑在哪 | 耗时 | 说明 |
|---|---|---|---|
| Static Checks | ubuntu | ~30 秒 | 静态检查,便宜 |
| Build & Test | macos-14 | 5-10 分钟 | 编译 + 单测 |
| Upload to TestFlight | macos-14 | 15-25 分钟 | **需手动触发**,默认不跑 |

### 重点看 Summary 页

构建失败时**不要去翻日志**。直接看该次运行的 **Summary**,那里有:

```
### 编译结果:47 条 error

#### 错误最集中的文件(先修这些)
     12 RoomViewController.swift : error: ...
      8 SeatGridView.swift : error: ...

#### 前 40 条错误原文
...
```

**把 Summary 里的内容复制给我**,我就能一次性修一批。

---

## 常见问题

| 现象 | 原因 | 处理 |
|---|---|---|
| 双击后闪一下就关 | 没装 git | 按第 1 步装;`.cmd` 里已做了检测并会暂停 |
| push 报 `rejected` | 远程仓库建的时候勾了 README | `git pull --rebase origin main` 再推 |
| 认证反复失败 | 用了账号密码 | 改用 Personal Access Token |
| CI 报 `xcodegen: command not found` | brew 装失败 | 重跑一次 |
| 想看完整日志 | — | 运行页底部 Artifacts 里有 `build.log` |

---

## 附:不想装 git 的替代方案

用 GitHub 网页的 **uploading an existing file** 也能传,但有两个坑:

1. **点开头的目录传不上去**(`.github/`、`.gitignore`)
2. 需要手动在网页上新建 `.github/workflows/ios-compile.yml`,把本地文件内容粘贴进去

**建议还是装 git**,一次装好后面都省事。
