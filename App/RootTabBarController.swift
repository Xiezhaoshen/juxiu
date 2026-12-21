import UIKit

/// 主容器:首页 / 广场 / 消息 / 我的。
///
/// **为什么不用系统 TabBar**:安卓底部是「平底黑条 + 上方绿色弧线」,
/// 而 iOS 26 的系统 TabBar 是悬浮胶囊 —— 外观差得很远,改 appearance 也变不回去。
/// 所以这里隐藏系统栏,自绘一条,并用 `additionalSafeAreaInsets` 把内容顶起来,
/// 免得内容被自绘栏盖住。
final class RootTabBarController: UITabBarController {

    /// 自绘栏高度(不含底部安全区)
    private let barHeight: CGFloat = 56

    private let customBar = UIView()
    private let arcLayer = CAShapeLayer()
    private var itemButtons: [UIButton] = []

    private let titles = ["首页", "广场", "消息", "我的"]
    private let icons = ["house", "square.grid.2x2", "bubble.left", "person"]
    private let selectedIcons = ["house.fill", "square.grid.2x2.fill", "bubble.left.fill", "person.fill"]

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        configureChildren()
        configureSystemTabBarHidden()
        configureCustomBar()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateArcPath()
        syncSelection()
    }

    // MARK: - 子控制器

    private func configureChildren() {
        let home = HomeViewController()
        let square = SquareViewController()
        let message = MessageViewController()
        let profile = ProfileViewController()

        let controllers: [UIViewController] = [home, square, message, profile]
        viewControllers = controllers.map { UINavigationController(rootViewController: $0) }

        // 把内容顶到自绘栏之上:iOS 不会再自动为隐藏的系统栏留位
        for controller in viewControllers ?? [] {
            controller.additionalSafeAreaInsets.bottom = barHeight
        }
    }

    private func configureSystemTabBarHidden() {
        tabBar.isHidden = true
    }

    // MARK: - 自绘栏

    private func configureCustomBar() {
        customBar.backgroundColor = Theme.Color.androidBar
        customBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(customBar)

        // 上方那条绿色弧线
        arcLayer.strokeColor = Theme.Color.androidAccent.withAlphaComponent(0.55).cgColor
        arcLayer.fillColor = UIColor.clear.cgColor
        arcLayer.lineWidth = 1.5
        customBar.layer.addSublayer(arcLayer)

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false
        customBar.addSubview(stack)

        for index in 0..<titles.count {
            let button = UIButton(type: .custom)
            button.tag = index
            button.addTarget(self, action: #selector(itemTapped(_:)), for: .touchUpInside)
            itemButtons.append(button)
            stack.addArrangedSubview(button)
        }

        NSLayoutConstraint.activate([
            customBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            customBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            customBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            customBar.heightAnchor.constraint(equalToConstant: barHeight),

            stack.topAnchor.constraint(equalTo: customBar.topAnchor),
            stack.leadingAnchor.constraint(equalTo: customBar.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: customBar.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: customBar.bottomAnchor)
        ])

        // 图标与文字:用 tag 区分,方便同步选中态
        for (index, button) in itemButtons.enumerated() {
            let icon = UIImageView(image: UIImage(systemName: icons[index]))
            icon.tag = 100
            icon.tintColor = Theme.Color.androidInactive
            icon.contentMode = .scaleAspectFit
            icon.isUserInteractionEnabled = false
            icon.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(icon)

            let label = UILabel()
            label.tag = 200
            label.text = titles[index]
            label.font = Theme.Font.caption
            label.textColor = Theme.Color.androidInactive
            label.textAlignment = .center
            label.isUserInteractionEnabled = false
            label.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(label)

            NSLayoutConstraint.activate([
                icon.centerXAnchor.constraint(equalTo: button.centerXAnchor),
                icon.topAnchor.constraint(equalTo: button.topAnchor, constant: 8),
                icon.widthAnchor.constraint(equalToConstant: 24),
                icon.heightAnchor.constraint(equalToConstant: 24),

                label.topAnchor.constraint(equalTo: icon.bottomAnchor, constant: 3),
                label.leadingAnchor.constraint(equalTo: button.leadingAnchor),
                label.trailingAnchor.constraint(equalTo: button.trailingAnchor)
            ])
        }
    }

    private func updateArcPath() {
        let width = view.bounds.width
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: 2))
        // 中间微微拱起,模仿安卓那条弧线
        path.addQuadCurve(to: CGPoint(x: width, y: 2),
                          controlPoint: CGPoint(x: width / 2, y: -4))
        arcLayer.path = path.cgPath
        arcLayer.frame = customBar.bounds
    }

    // MARK: - 选中态

    @objc private func itemTapped(_ sender: UIButton) {
        selectedIndex = sender.tag
        syncSelection()
    }

    private func syncSelection() {
        for (index, button) in itemButtons.enumerated() {
            let isSelected = index == selectedIndex
            let color = isSelected ? Theme.Color.androidAccent : Theme.Color.androidInactive
            (button.viewWithTag(100) as? UIImageView)?.image =
                UIImage(systemName: isSelected ? selectedIcons[index] : icons[index])
            (button.viewWithTag(100) as? UIImageView)?.tintColor = color
            (button.viewWithTag(200) as? UILabel)?.textColor = color
        }
    }
}
