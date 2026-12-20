#Requires -Version 5.1
<#
.SYNOPSIS
    把 juxiu-ios 推送到 GitHub。

.DESCRIPTION
    为什么需要这个脚本:
    在本会话里,AI 的命令行出口被沙箱拦了 HTTPS(只放行 HTTP),
    而且这台机器没装 git。所以在「你自己的终端」里跑这个脚本完成推送。

    前置:装好 Git for Windows(https://git-scm.com/download/win,用浏览器下载)。

.EXAMPLE
    # 先在 GitHub 网页建一个空仓库(不要勾选 README/.gitignore),然后:
    .\Scripts\push-to-github.ps1 -RepoUrl https://github.com/你的账号/juxiu-ios.git

.EXAMPLE
    # 只想先在本地建提交,稍后再推:
    .\Scripts\push-to-github.ps1
#>

param(
    [string]$RepoUrl = "",
    [string]$Branch = "main",
    [string]$CommitMessage = "feat: 炬秀直播 iOS 客户端(P0-P3 源码 + 328 单测 + CI)"
)

$ErrorActionPreference = "Stop"

function Write-Step($text) { Write-Host "`n>>> $text" -ForegroundColor Cyan }
function Write-Ok($text)   { Write-Host "  [OK] $text" -ForegroundColor Green }
function Write-Warn2($text){ Write-Host "  [!!] $text" -ForegroundColor Yellow }

# ── 0. 定位到工程根 ────────────────────────────────────────────
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $scriptDir

Write-Step "工程根目录"
Write-Host "  $root"

if (-not (Test-Path (Join-Path $root "project.yml"))) {
    throw "这里不像 juxiu-ios 根目录(没找到 project.yml)。请把本脚本放在 Scripts\ 下。"
}

# 安全检查:绝不能把整个工作区(含商业源码与数据库)推上去
if (Test-Path (Join-Path $root "化州源码 (2)")) {
    throw "检测到这是工作区根目录(含「化州源码 (2)」)。只能推 juxiu-ios 子目录,请修正脚本位置。"
}

# ── 1. 检查 git ───────────────────────────────────────────────
Write-Step "检查 git"
$git = Get-Command git -ErrorAction SilentlyContinue
if (-not $git) {
    Write-Warn2 "未安装 git"
    Write-Host @"

  请先用浏览器下载安装 Git for Windows:
      https://git-scm.com/download/win

  安装时保持默认选项即可。装完请【关闭并重开】终端,再运行本脚本。
"@ -ForegroundColor Yellow
    exit 1
}
Write-Ok "git $((& git --version) -replace 'git version ','')"

# ── 2. 清理不该入库的文件 ─────────────────────────────────────
Write-Step "清理构建产物与缓存"
$junk = @()
$junk += Get-ChildItem $root -Recurse -Include *.pyc -File -ErrorAction SilentlyContinue
$junk += Get-ChildItem $root -Recurse -Directory -Filter __pycache__ -ErrorAction SilentlyContinue
$junk += Get-ChildItem $root -Recurse -Directory -Include build,DerivedData,Pods -ErrorAction SilentlyContinue
$junk += Get-ChildItem $root -Recurse -Include *.xcodeproj,*.xcworkspace -ErrorAction SilentlyContinue

if ($junk.Count -gt 0) {
    $junk | ForEach-Object {
        if (Test-Path $_.FullName) { Remove-Item $_.FullName -Recurse -Force -ErrorAction SilentlyContinue }
    }
    Write-Ok "清理了 $($junk.Count) 项"
} else {
    Write-Ok "无需清理"
}

# ── 3. 密钥自检 ───────────────────────────────────────────────
Write-Step "扫描明文密钥"
$patterns = 'secretKey\s*[:=]\s*["''][A-Za-z0-9]{8,}', 'accessKeyId\s*[:=]\s*["''][A-Za-z0-9]{8,}', 'password\s*[:=]\s*["''][^"'']{6,}["'']'
$leaks = @()
foreach ($p in $patterns) {
    $hits = Get-ChildItem $root -Recurse -File -Include *.swift,*.yml,*.yaml,*.json,*.plist,*.py,*.sh -ErrorAction SilentlyContinue |
        Select-String -Pattern $p -ErrorAction SilentlyContinue
    if ($hits) { $leaks += $hits }
}
if ($leaks.Count -gt 0) {
    Write-Warn2 "发现疑似明文密钥,请人工确认后再推:"
    $leaks | Select-Object -First 5 | ForEach-Object {
        Write-Host ("      {0}:{1}" -f (Split-Path $_.Path -Leaf), $_.LineNumber) -ForegroundColor Yellow
    }
    $ans = Read-Host "  确认继续?(yes/no)"
    if ($ans -ne "yes") { Write-Host "已取消。"; exit 1 }
} else {
    Write-Ok "未发现明文密钥"
}

# ── 4. 初始化仓库 ─────────────────────────────────────────────
Write-Step "初始化 git 仓库"
Push-Location $root
try {
    if (-not (Test-Path ".git")) {
        & git init | Out-Null
        Write-Ok "已 git init"
    } else {
        Write-Ok "已存在 .git"
    }

    & git symbolic-ref HEAD "refs/heads/$Branch" 2>$null

    Write-Step "暂存文件"
    & git add -A
    $staged = (& git diff --cached --name-only | Measure-Object).Count
    Write-Ok "暂存 $staged 个文件"

    Write-Step "创建提交"
    $hasCommit = (& git rev-parse --verify HEAD 2>$null)
    $pending = (& git diff --cached --name-only | Measure-Object).Count
    if (-not $hasCommit) {
        & git commit -m $CommitMessage | Out-Null
        Write-Ok "已创建首个提交"
    } elseif ($pending -gt 0) {
        & git commit -m $CommitMessage | Out-Null
        Write-Ok "已提交 $pending 个变更"
    } else {
        Write-Ok "工作区干净,已有提交,跳过(不会产生空提交)"
    }
    Write-Ok ((& git log -1 --pretty=format:"%h %s"))
}
finally {
    Pop-Location
}

# ── 5. 推送 ───────────────────────────────────────────────────
if ([string]::IsNullOrWhiteSpace($RepoUrl)) {
    Write-Host @"

  本地提交已完成,尚未推送。

  下一步:
    1. 用浏览器打开 https://github.com/new
    2. 仓库名随意(如 juxiu-ios),可见性建议 **Private**
    3. 不要勾选 "Add a README file" / ".gitignore" / "license"(否则会冲突)
    4. 复制仓库地址,重新运行:
         .\Scripts\push-to-github.ps1 -RepoUrl https://github.com/你的账号/仓库名.git

"@ -ForegroundColor Cyan
    exit 0
}

Write-Step "推送到 $RepoUrl"
Push-Location $root
try {
    $existing = (& git remote 2>$null)
    if ($existing -contains "origin") {
        & git remote set-url origin $RepoUrl
    } else {
        & git remote add origin $RepoUrl
    }

    & git push -u origin $Branch

    if ($LASTEXITCODE -ne 0) {
        Write-Warn2 "推送失败"
        Write-Host @"

  常见原因:
    · 仓库里已经有 README 等文件 -> 先 git pull --rebase origin $Branch
    · 认证失败 -> GitHub 已不支持密码,请用 Personal Access Token 作为密码
      (Settings -> Developer settings -> Personal access tokens -> 勾选 repo)
    · 网络问题 -> 你可能需要代理
"@ -ForegroundColor Yellow
        exit 1
    }
    Write-Ok "推送完成"
}
finally {
    Pop-Location
}

Write-Host @"

════════════════════════════════════════════
 下一步:看 CI 结果
════════════════════════════════════════════

  1. 打开 https://github.com/你的账号/仓库名/actions
  2. 等 "iOS CI" 跑完(约 5-10 分钟)
  3. 点进去看 Summary 页 —— 编译错误会按文件聚合列出来
  4. 把 Summary 里的错误内容复制给我
"@ -ForegroundColor Cyan
