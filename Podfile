# =============================================================================
# 炬秀直播 iOS · Podfile
#
# 设计原则:P0 阶段**不装任何 Pod 也能编译运行**。
# 所有 SDK 调用都包在 `#if canImport(...)` 里,缺 Pod 时自动降级为空实现,
# 这样 CI 上只要一行 `xcodebuild` 就能验证「代码本身是否写对」,
# 不需要在 CI 里拉几百 MB 的腾讯云 SDK。
#
# 只有在需要真机验证直播/IM/动画时,才执行 `pod install`。
# 验证完成后建议同时跑一次 `xcodebuild`,确认 canImport 分支能过编译。
# =============================================================================

platform :ios, '15.0'
use_frameworks!
inhibit_all_warnings!

target 'JuxiuLive' do

  # ---- 音视频 / 直播 ----------------------------------------------------
  # TRTC 提供推拉流、连麦、跨房 PK、旁路推流。
  # 注意:iOS 版需要在 AppDelegate 里调用 TXLiveBase 的 licence 接口(如购买的是付费版)。
  pod 'TXLiteAVSDK_TRTC'

  # ---- IM ---------------------------------------------------------------
  # 直播间的公屏、礼物、麦位、PK、红包全部走 IM 群自定义消息(94 个 cmd)。
  pod 'TXIMSDK_Plus_iOS'

  # ---- 通话 UI(1v1 / 群通话)--------------------------------------------
  # pod 'TUICallKit'

  # ---- 动画 -------------------------------------------------------------
  # 礼物、头像框、麦位光圈、进场、爵位横幅。
  # SVGA 与 VAP 共用同一份资源文件,美术产出不需要重做。
  pod 'SVGAPlayer'
  # pod 'QGVAPLayer'

  # ---- 图片 -------------------------------------------------------------
  # P0 用自带的 ImageLoader(URLSession + NSCache),上量前替换为 SDWebImage。
  # pod 'SDWebImage', '~> 5.18'

  # ---- 布局 -------------------------------------------------------------
  # P0 全部用原生 Auto Layout,不引入 SnapKit。页面量上来后可评估。

  # ---- 实名认证(腾讯慧眼)-----------------------------------------------
  # pod 'WbCloudFaceLiveSdk'  # 私有源,需向腾讯云申请

  # ---- 崩溃上报 ---------------------------------------------------------
  # pod 'Bugly'

  # 如果 Pods 装完后编译报 canImport 分支的错,
  # 说明 Swift 侧引用的模块名与 Pod 名不一致,请以 `pod ipc spec` 输出的 module_name 为准。
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
      config.build_settings['ENABLE_BITCODE'] = 'NO'
      # SVGAPlayer 2.5.7 的 protobuf 代码用了 OSAtomicCompareAndSwapPtrBarrier,
      # 新 Xcode 需要显式引入头文件(与 CI 的 Podfile 保持一致)。
      if target.name == 'SVGAPlayer'
        config.build_settings['OTHER_CFLAGS'] = '$(inherited) -include libkern/OSAtomic.h'
      end
    end
  end
end
