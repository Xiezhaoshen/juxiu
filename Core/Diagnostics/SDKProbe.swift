import Foundation

// =============================================================================
// SDK 探针
//
// 这些 `#warning` 的唯一作用是：**在构建日志里留下证据**，
// 证明 `#if canImport(...)` 分支到底有没有真的参与编译。
//
// 为什么需要它：主流程刻意做成「不装 Pod 也能编译」，
// 于是 LiveService / IMService / GiftAnimator 里 29 处 SDK 调用
// 在没有 Pod 时会退化成空实现 —— 那样「构建成功」什么都证明不了。
// 之前的做法是查产物里的符号（nm），但符号可能被链接器优化掉，不可靠；
// 编译期警告则是确定性的：出现在日志里就说明那个分支被编译器看到了。
//
// 预期：
//   · 不装 Pod 的构建 → 三行 "未启用"
//   · 装 Pod 的构建   → 三行 "已启用"
// =============================================================================

#if canImport(TXLiteAVSDK_TRTC)
#warning("SDK-PROBE: TRTC 已启用")
#else
#warning("SDK-PROBE: TRTC 未启用")
#endif

#if canImport(ImSDK_Plus) || canImport(TXIMSDK_Plus_iOS)
#warning("SDK-PROBE: IM 已启用")
#else
#warning("SDK-PROBE: IM 未启用")
#endif

#if canImport(SVGAPlayer)
#warning("SDK-PROBE: SVGA 已启用")
#else
#warning("SDK-PROBE: SVGA 未启用")
#endif
