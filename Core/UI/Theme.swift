import UIKit

/// 设计令牌。
///
/// 色值取自 Android `app/src/main/res/values/colors.xml`(`main = #EA4158`,`colorTheme = #000000`),
/// 但这里**只保留语义名**,不暴露 `color_7b7f96` 这类以值命名的 key——
/// Android 端正是被这种命名拖累,改一次主色要全仓搜索。
enum Theme {

    enum Color {
        /// 品牌主色(Android `main`)
        static let brand = UIColor(hex: 0xEA4158)
        static let brandPressed = UIColor(hex: 0xC93347)

        /// 页面底色(秀场类产品默认深色)
        static let background = UIColor(hex: 0x0B0B0F)
        static let surface = UIColor(hex: 0x16161C)
        static let surfaceElevated = UIColor(hex: 0x1F1F27)

        static let separator = UIColor(hex: 0x2A2A33)

        static let textPrimary = UIColor(hex: 0xF5F5F7)
        static let textSecondary = UIColor(hex: 0xA0A0AB)
        static let textTertiary = UIColor(hex: 0x6E6E7A)

        static let live = UIColor(hex: 0xFF3B5C)
        static let gold = UIColor(hex: 0xFFC53D)
        static let success = UIColor(hex: 0x33C48D)

        static func scrim(_ alpha: CGFloat = 0.55) -> UIColor {
            UIColor.black.withAlphaComponent(alpha)
        }
    }

    enum Font {
        static let caption = UIFont.systemFont(ofSize: 11, weight: .regular)
        static let footnote = UIFont.systemFont(ofSize: 13, weight: .regular)
        static let body = UIFont.systemFont(ofSize: 15, weight: .regular)
        static let bodyMedium = UIFont.systemFont(ofSize: 15, weight: .medium)
        static let title = UIFont.systemFont(ofSize: 17, weight: .semibold)
        static let headline = UIFont.systemFont(ofSize: 20, weight: .bold)
        static let number = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .medium)
    }

    enum Metric {
        /// Android 设计稿基准宽度 375(`design_width_in_dp=375`)
        static let designWidth: CGFloat = 375
        static let horizontalInset: CGFloat = 16
        static let cornerSmall: CGFloat = 6
        static let cornerMedium: CGFloat = 12
        static let cornerLarge: CGFloat = 18
        static let cellHeight: CGFloat = 56
    }
}

// MARK: - UIColor 便利

extension UIColor {

    convenience init(hex: UInt32, alpha: CGFloat = 1.0) {
        let red = CGFloat((hex & 0xFF0000) >> 16) / 255.0
        let green = CGFloat((hex & 0x00FF00) >> 8) / 255.0
        let blue = CGFloat(hex & 0x0000FF) / 255.0
        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }
}
