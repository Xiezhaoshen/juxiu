#!/bin/bash
# =============================================================================
# 炬秀直播 iOS · 一键引导脚本(macOS)
#
# 用法:
#   cd juxiu-ios
#   ./Scripts/bootstrap.sh              # 只生成工程(不装 Pod)
#   ./Scripts/bootstrap.sh --with-pods  # 生成工程 + 安装腾讯云 SDK
# =============================================================================

set -euo pipefail

cd "$(dirname "$0")/.."

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[0;33m'; RED='\033[0;31m'; NC='\033[0m'
info()  { echo -e "${BLUE}[INFO]${NC} $1"; }
ok()    { echo -e "${GREEN}[ OK ]${NC} $1"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
fail()  { echo -e "${RED}[FAIL]${NC} $1"; exit 1; }

# ---------------------------------------------------------------- 环境检查
info "检查 Xcode..."
xcodebuild -version >/dev/null 2>&1 || fail "未找到 Xcode,请先在 App Store 安装"
xcodebuild -version | head -1

info "检查 XcodeGen..."
if ! command -v xcodegen >/dev/null 2>&1; then
    warn "未安装 XcodeGen,尝试通过 Homebrew 安装..."
    command -v brew >/dev/null 2>&1 || fail "未找到 Homebrew,请先安装:https://brew.sh"
    brew install xcodegen
fi
ok "XcodeGen $(xcodegen --version)"

# ---------------------------------------------------------------- 生成工程
info "根据 project.yml 生成 Xcode 工程..."
xcodegen generate
ok "已生成 JuxiuLive.xcodeproj"

# ---------------------------------------------------------------- Pods
if [[ "${1:-}" == "--with-pods" ]]; then
    info "安装 CocoaPods 依赖..."
    command -v pod >/dev/null 2>&1 || {
        warn "未安装 CocoaPods,执行 gem install cocoapods"
        sudo gem install cocoapods
    }
    pod install --repo-update
    ok "依赖安装完成,请打开 JuxiuLive.xcworkspace"
else
    warn "跳过 Pods。当前为「无 SDK 模式」:直播/IM/礼物动画会降级为空实现,"
    warn "但工程可以编译运行,用于验证 UI 与接口链路。"
    warn "需要真机验证直播时,执行: ./Scripts/bootstrap.sh --with-pods"
fi

# ---------------------------------------------------------------- 收尾提示
echo
ok "完成。后续操作:"
echo "  1) 打开工程:  open JuxiuLive.xcodeproj     # 有 Pods 时用 .xcworkspace"
echo "  2) 填腾讯云:  编辑 project.yml 中 TENCENT_SDK_APP_ID,再重新生成"
echo "  3) 命令行编译: xcodebuild -project JuxiuLive.xcodeproj -scheme JuxiuLive \\"
echo "                   -destination 'generic/platform=iOS Simulator' build"
echo "  4) 首次运行后请打开【自检】Tab,逐个点接口确认后端契约"
