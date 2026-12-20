import Foundation
import UIKit

#if canImport(SVGAPlayer)
import SVGAPlayer
#endif

/// 礼物 / 进场 / 爵位动画播放器。
///
/// Android 端同时用了两套:
/// - **SVGA** 2.6.1 — 礼物、头像框、麦位光圈、声波
/// - **VAP** 2.0.28 — 大礼物横幅、进场特效、爵位开通(带「融合槽」:
///   `vapc.json` 定义 01 昵称 / 02 文案 / 03 头像 / 04-05 徽章,播放时把实时数据贴进动画层)
///
/// iOS 侧对应 `SVGAPlayer-iOS` 与腾讯 VAP iOS(`QGVAPWrapView`)。
/// 两者都支持同一份 `.svga` / `.vap` 资源文件,**美术资源不需要重做**。
///
/// P0 只实现 SVGA 通道(API 稳定、易于验证):
/// VAP 的融合槽协议需要在真机上对着 `vapc.json` 逐槽位校验,
/// 放在 P1 与礼物动效一起做,避免现在写出「看起来对但跑不起来」的代码。
final class GiftAnimator {

    static let shared = GiftAnimator()

    enum Format {
        case svga
        case vap
        case unsupported

        init(url: URL) {
            switch url.pathExtension.lowercased() {
            case "svga": self = .svga
            case "vap", "mp4": self = .vap
            default: self = .unsupported
            }
        }
    }

    private var cache: [String: Any] = [:]

    private init() {}

    /// 在容器里播放一个动画。播放结束后自动移除。
    @discardableResult
    func play(url: URL, in container: UIView, loops: Int = 1,
              completion: ((Bool) -> Void)? = nil) -> UIView? {

        switch Format(url: url) {
        case .svga:
            return playSVGA(url: url, in: container, loops: loops, completion: completion)

        case .vap:
            Log.warn("VAP 动画待接入(P1):\(url.lastPathComponent),暂以静态占位")
            completion?(false)
            return nil

        case .unsupported:
            Log.warn("不支持的动画格式:\(url.lastPathComponent)")
            completion?(false)
            return nil
        }
    }

    // MARK: - SVGA

    #if canImport(SVGAPlayer)
    private func playSVGA(url: URL, in container: UIView, loops: Int,
                          completion: ((Bool) -> Void)?) -> UIView? {

        let player = SVGAPlayer(frame: container.bounds)
        player.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        player.contentMode = .scaleAspectFit
        // SVGAPlayer.loops 是 Int32
        player.loops = Int32(loops)
        container.addSubview(player)

        // SVGAParser 没有 shared 单例(实测:type 'SVGAParser' has no member 'shared')
        SVGAParser().parse(with: url, completionBlock: { [weak player] (videoItem: SVGAVideoEntity?) in
            guard let player else { return }
            player.videoItem = videoItem
            player.startAnimation()
        }, failureBlock: { error in
            Log.error("SVGA 解析失败 \(url.lastPathComponent): \(error?.localizedDescription ?? "")")
            player.removeFromSuperview()
            completion?(false)
        })

        // SVGA 没有「播放完成」的 block 回调,用时长估算 + 轮询保守清理。
        // 更好的做法是子类化 SVGAPlayer 覆写 drawFrame 判定末帧,放到 P1 做。
        DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(max(loops, 1) * 4)) {
            player.stopAnimation()
            player.removeFromSuperview()
            completion?(true)
        }

        return player
    }
    #else
    private func playSVGA(url: URL, in container: UIView, loops: Int,
                          completion: ((Bool) -> Void)?) -> UIView? {
        Log.warn("SVGAPlayer 未安装,动画降级:\(url.lastPathComponent)")
        completion?(false)
        return nil
    }
    #endif

    // MARK: - 预加载

    func preload(urls: [URL]) {
        #if canImport(SVGAPlayer)
        for url in urls {
            SVGAParser().parse(with: url, completionBlock: { [weak self] (videoItem: SVGAVideoEntity?) in
                self?.cache[url.lastPathComponent] = videoItem
            }, failureBlock: { error in
                Log.warn("预加载失败 \(url.lastPathComponent): \(error?.localizedDescription ?? "")")
            })
        }
        #endif
    }
}
