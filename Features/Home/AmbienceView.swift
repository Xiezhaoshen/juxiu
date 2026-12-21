import UIKit

/// 首页背景「深空星轨」。
///
/// 直接移植安卓 `bg_home_ambience.xml` 的两条矢量路径:
/// 圆心在屏幕右上外侧,两条同心大圆弧,颜色从绿过渡到黄绿再到黄。
/// 原图是**渐变描边**,iOS 的 CAShapeLayer 不支持渐变 stroke,
/// 所以这里用两段纯色 + 透明度近似(视觉差别很小,但能少一个离屏遮罩)。
final class AmbienceView: UIView {

    private let innerArc: [CGPoint] = [
        CGPoint(x: 126, y: -0.5), CGPoint(x: 122.5, y: 11.6), CGPoint(x: 119.4, y: 23.8), CGPoint(x: 116.6, y: 36.1),
        CGPoint(x: 114.3, y: 48.5), CGPoint(x: 112.3, y: 60.9), CGPoint(x: 110.6, y: 73.4), CGPoint(x: 109.4, y: 85.9),
        CGPoint(x: 108.6, y: 98.4), CGPoint(x: 108.1, y: 111), CGPoint(x: 108, y: 123.6), CGPoint(x: 108.3, y: 136.2),
        CGPoint(x: 109, y: 148.7), CGPoint(x: 110.1, y: 161.3), CGPoint(x: 111.5, y: 173.8), CGPoint(x: 113.4, y: 186.2),
        CGPoint(x: 115.6, y: 198.6), CGPoint(x: 118.2, y: 210.9), CGPoint(x: 121.1, y: 223.2), CGPoint(x: 124.5, y: 235.3),
        CGPoint(x: 128.2, y: 247.3), CGPoint(x: 132.2, y: 259.2), CGPoint(x: 136.7, y: 271), CGPoint(x: 141.5, y: 282.6),
        CGPoint(x: 146.6, y: 294.1), CGPoint(x: 152.1, y: 305.4), CGPoint(x: 157.9, y: 316.6), CGPoint(x: 164.1, y: 327.6),
        CGPoint(x: 170.6, y: 338.3), CGPoint(x: 177.4, y: 348.9), CGPoint(x: 184.6, y: 359.2), CGPoint(x: 192, y: 369.4),
        CGPoint(x: 199.8, y: 379.3), CGPoint(x: 207.9, y: 388.9), CGPoint(x: 216.2, y: 398.3), CGPoint(x: 224.9, y: 407.5),
        CGPoint(x: 233.8, y: 416.4), CGPoint(x: 243, y: 425), CGPoint(x: 252.4, y: 433.3), CGPoint(x: 262.1, y: 441.3),
        CGPoint(x: 272.1, y: 449), CGPoint(x: 282.2, y: 456.5), CGPoint(x: 292.6, y: 463.6), CGPoint(x: 303.2, y: 470.3),
        CGPoint(x: 314, y: 476.8), CGPoint(x: 325, y: 482.9), CGPoint(x: 336.2, y: 488.7), CGPoint(x: 347.5, y: 494.2),
        CGPoint(x: 359, y: 499.2),
    ]

    private let outerArc: [CGPoint] = [
        CGPoint(x: 68.6, y: -18), CGPoint(x: 64.6, y: -4.2), CGPoint(x: 61, y: 9.8), CGPoint(x: 57.9, y: 23.9),
        CGPoint(x: 55.2, y: 38), CGPoint(x: 52.9, y: 52.3), CGPoint(x: 51, y: 66.6), CGPoint(x: 49.6, y: 80.9),
        CGPoint(x: 48.6, y: 95.3), CGPoint(x: 48.1, y: 109.7), CGPoint(x: 48, y: 124.1), CGPoint(x: 48.4, y: 138.5),
        CGPoint(x: 49.1, y: 152.9), CGPoint(x: 50.4, y: 167.3), CGPoint(x: 52, y: 181.6), CGPoint(x: 54.1, y: 195.9),
        CGPoint(x: 56.7, y: 210.1), CGPoint(x: 59.6, y: 224.2), CGPoint(x: 63, y: 238.2), CGPoint(x: 66.9, y: 252.1),
        CGPoint(x: 71.1, y: 265.9), CGPoint(x: 75.8, y: 279.5), CGPoint(x: 80.8, y: 293), CGPoint(x: 86.3, y: 306.3),
        CGPoint(x: 92.2, y: 319.5), CGPoint(x: 98.5, y: 332.4), CGPoint(x: 105.2, y: 345.2), CGPoint(x: 112.3, y: 357.8),
        CGPoint(x: 119.7, y: 370.1), CGPoint(x: 127.5, y: 382.2), CGPoint(x: 135.7, y: 394.1), CGPoint(x: 144.3, y: 405.7),
        CGPoint(x: 153.2, y: 417), CGPoint(x: 162.4, y: 428.1), CGPoint(x: 172, y: 438.9), CGPoint(x: 181.9, y: 449.4),
        CGPoint(x: 192.1, y: 459.5), CGPoint(x: 202.6, y: 469.4), CGPoint(x: 213.5, y: 478.9), CGPoint(x: 224.6, y: 488.1),
        CGPoint(x: 235.9, y: 497), CGPoint(x: 247.6, y: 505.5), CGPoint(x: 259.5, y: 513.6), CGPoint(x: 271.6, y: 521.4),
        CGPoint(x: 284, y: 528.8), CGPoint(x: 296.6, y: 535.8), CGPoint(x: 309.4, y: 542.4), CGPoint(x: 322.4, y: 548.6),
        CGPoint(x: 335.6, y: 554.5),
    ]

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }

        // 安卓的 viewport 是 360x720,画到整屏高宽上
        let scaleX = rect.width / 360
        let scaleY = rect.height / 720
        context.saveGState()
        context.scaleBy(x: scaleX, y: scaleY)

        draw(points: outerArc, color: UIColor(hex: 0x57D975, alpha: 0.30), width: 1.2, in: context)
        draw(points: innerArc, color: UIColor(hex: 0x7FDF87, alpha: 0.45), width: 1.4, in: context)

        context.restoreGState()
    }

    private func draw(points: [CGPoint], color: UIColor, width: CGFloat, in context: CGContext) {
        guard points.count > 1 else { return }
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(width)
        context.setLineCap(.round)
        context.addLines(between: points)
        context.strokePath()
    }
}
