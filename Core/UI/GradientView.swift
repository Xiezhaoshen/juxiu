import UIKit

/// 垂直渐变的背景层。
///
/// 安卓首页是一整块深绿渐变（`#124C31 → #051811`），
/// 不是纯色。用 `layerClass` 换成 `CAGradientLayer`，
/// 这样它随视图自动 resize，不需要手动维护 frame。
final class GradientView: UIView {

    override class var layerClass: AnyClass { CAGradientLayer.self }

    private var gradientLayer: CAGradientLayer { layer as! CAGradientLayer }

    init(top: UIColor, bottom: UIColor) {
        super.init(frame: .zero)
        gradientLayer.colors = [top.cgColor, bottom.cgColor]
        gradientLayer.locations = [0, 1]
        // 上→下
        gradientLayer.startPoint = CGPoint(x: 0.5, y: 0)
        gradientLayer.endPoint = CGPoint(x: 0.5, y: 1)
        isUserInteractionEnabled = false
    }

    /// 任意方向、任意色标。
    /// 安卓的 drawable 里很常见 `angle=0` 的三段渐变,所以要支持多色 + 横向。
    init(colors: [UIColor], start: CGPoint, end: CGPoint) {
        super.init(frame: .zero)
        gradientLayer.colors = colors.map(\.cgColor)
        gradientLayer.startPoint = start
        gradientLayer.endPoint = end
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension Theme {
    /// 安卓风格的整页渐变背景。
    static func androidBackground() -> GradientView {
        GradientView(top: Color.androidBgTop, bottom: Color.androidBgBottom)
    }
}
