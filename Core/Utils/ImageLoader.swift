import UIKit

/// 轻量图片加载器。
///
/// 刻意**不**在 P0 引入 SDWebImage / Kingfisher:
/// 目标是「不装任何 Pod 也能编译并跑通链路」。
/// 这里用 `URLSession` + `NSCache` 实现最小可用版本,
/// P1 再替换成 SDWebImage(它自带磁盘缓存、渐进式解码、GIF 支持)。
/// 对外只暴露 `setImage(url:)`,替换实现时调用方不用改。
final class ImageLoader {

    static let shared = ImageLoader()

    private let cache = NSCache<NSURL, UIImage>()
    private let session: URLSession

    /// 记录每个 ImageView 当前请求的 URL,用于防止 cell 复用导致的「错图」。
    private var pendingURLs: [ObjectIdentifier: URL] = [:]

    private init() {
        cache.countLimit = 300
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.requestCachePolicy = .returnCacheDataElseLoad
        session = URLSession(configuration: config)
    }

    func load(url: URL, completion: @escaping (UIImage?) -> Void) {
        if let cached = cache.object(forKey: url as NSURL) {
            completion(cached)
            return
        }

        session.dataTask(with: url) { [weak self] data, _, _ in
            let image = data.flatMap(UIImage.init(data:))
            if let image {
                self?.cache.setObject(image, forKey: url as NSURL)
            }
            DispatchQueue.main.async { completion(image) }
        }
        .resume()
    }

    func registerPendingURL(_ url: URL, for view: UIView) {
        pendingURLs[ObjectIdentifier(view)] = url
    }

    func isPendingURL(_ url: URL, for view: UIView) -> Bool {
        pendingURLs[ObjectIdentifier(view)] == url
    }

    func clearPending(for view: UIView) {
        pendingURLs.removeValue(forKey: ObjectIdentifier(view))
    }

    /// 清空内存缓存。设置页的「清除缓存」用。
    func clearCache() {
        cache.removeAllObjects()
        pendingURLs.removeAll()
        Log.uiLog("图片缓存已清空")
    }
}

extension UIImageView {

    /// 带复用保护的加载方法。
    func setImage(url: URL?, placeholder: UIImage? = nil) {
        image = placeholder

        guard let url else {
            ImageLoader.shared.clearPending(for: self)
            return
        }

        ImageLoader.shared.registerPendingURL(url, for: self)

        ImageLoader.shared.load(url: url) { [weak self] image in
            guard let self, ImageLoader.shared.isPendingURL(url, for: self) else { return }
            if let image { self.image = image }
        }
    }
}
