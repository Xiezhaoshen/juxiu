import UIKit

/// 主容器:首页 / 广场 / 消息 / 我的。
///
/// **为什么不用系统 TabBar**:安卓底部是「平底黑条 + 顶边波浪」,
/// 而 iOS 26 的系统 TabBar 是悬浮胶囊 —— 改 appearance 也变不回去。
///
/// 波浪的做法:把自绘栏的背景换成一个 `CAShapeLayer`,
/// 它的顶边是一条随**选中项位置**起伏的曲线(选中处隆起一个包),
/// 切换 Tab 时用 `CABasicAnimation` 把 path 从旧形状补间到新形状,
/// 于是产生"水波跟着走"的效果。
final class RootTabBarController: UITabBarController {

    private let barHeight: CGFloat = 56

    private let customBar = UIView()
    private let waveFill = CAShapeLayer()
    private let waveStroke = CAShapeLayer()
    private var itemButtons: [UIButton] = []

    private let titles = ["首页", "广场", "消息", "我的"]
    private let icons = ["house", "square.grid.2x2", "bubble.left", "person"]
    private let selectedIcons = ["house.fill", "square.grid.2x2.fill", "bubble.left.fill", "person.fill"]

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        configureChildren()
        tabBar.isHidden = true
        configureCustomBar()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyWave(selected: selectedIndex, animated: false)
        syncSelection(animated: false)
    }

    // MARK: - 子控制器

    private func configureChildren() {
        let home = HomeViewController()
        let square = SquareViewController()
        let message = MessageViewController()
        let profile = ProfileViewController()

        viewControllers = [home, square, message, profile].map {
            UINavigationController(rootViewController: $0)
        }

        // 系统栏隐藏后 iOS 不再自动让位,必须自己把内容顶起来
        for controller in viewControllers ?? [] {
            // 二级页面(设置/钱包/房间等)要隐藏自绘底栏,
            // 否则底栏会盖住页面底部按钮。原先只隐藏了系统 tabBar,
            // 自绘栏一直留在最上层;这里用导航代理在 push 时收起。
            (controller as? UINavigationController)?.delegate = self
            controller.additionalSafeAreaInsets.bottom = barHeight
        }
    }

    // MARK: - 自绘栏

    private func configureCustomBar() {
        customBar.backgroundColor = .clear
        customBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(customBar)

        // 波浪填充(栏的底色)与描边(顶部那条亮绿细线)
        waveFill.fillColor = Theme.Color.androidBar.cgColor
        waveStroke.fillColor = UIColor.clear.cgColor
        waveStroke.strokeColor = Theme.Color.androidAccent.withAlphaComponent(0.55).cgColor
        waveStroke.lineWidth = 1.5
        customBar.layer.addSublayer(waveFill)
        customBar.layer.addSublayer(waveStroke)

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false
        customBar.addSubview(stack)

        for index in 0..<titles.count {
            let button = UIButton(type: .custom)
            button.tag = index
            button.addTarget(self, action: #selector(itemTapped(_:)), for: .touchUpInside)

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
                icon.topAnchor.constraint(equalTo: button.topAnchor, constant: 10),
                icon.widthAnchor.constraint(equalToConstant: 24),
                icon.heightAnchor.constraint(equalToConstant: 24),

                label.topAnchor.constraint(equalTo: icon.bottomAnchor, constant: 3),
                label.leadingAnchor.constraint(equalTo: button.leadingAnchor),
                label.trailingAnchor.constraint(equalTo: button.trailingAnchor)
            ])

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
    }

    /// 顶边波浪:选中项上方隆起一个包,两侧平滑回落到基线。
    ///
    /// - 基线在 `baseline`(栏顶部往下一点),隆起的包向上凸出 `humpHeight`。
    /// - 因为波浪要凸到栏外,`customBar` 不能裁剪子图层(默认就不裁剪)。
    private func wavePath(selected: Int, size: CGSize) -> UIBezierPath {
        let width = max(size.width, 1)
        let height = max(size.height, 1)
        let itemWidth = width / CGFloat(max(titles.count, 1))
        let centerX = itemWidth * (CGFloat(selected) + 0.5)
        let humpWidth = itemWidth * 0.62
        let humpHeight: CGFloat = 12
        let baseline: CGFloat = 6

        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: baseline))
        path.addLine(to: CGPoint(x: max(centerX - humpWidth, 0), y: baseline))

        // 上升段
        path.addCurve(to: CGPoint(x: centerX, y: baseline - humpHeight),
                      controlPoint1: CGPoint(x: centerX - humpWidth * 0.55, y: baseline),
                      controlPoint2: CGPoint(x: centerX - humpWidth * 0.32, y: baseline - humpHeight))

        // 下降段
        path.addCurve(to: CGPoint(x: min(centerX + humpWidth, width), y: baseline),
                      controlPoint1: CGPoint(x: centerX + humpWidth * 0.32, y: baseline - humpHeight),
                      controlPoint2: CGPoint(x: centerX + humpWidth * 0.55, y: baseline))

        path.addLine(to: CGPoint(x: width, y: baseline))
        path.addLine(to: CGPoint(x: width, y: height))
        path.addLine(to: CGPoint(x: 0, y: height))
        path.close()
        return path
    }

    private func applyWave(selected: Int, animated: Bool) {
        let size = customBar.bounds.size
        guard size.width > 0 else { return }

        let newPath = wavePath(selected: selected, size: size).cgPath
        waveFill.frame = customBar.bounds
        waveStroke.frame = customBar.bounds

        if animated, let oldPath = waveFill.path {
            let anim = CABasicAnimation(keyPath: "path")
            anim.fromValue = oldPath
            anim.toValue = newPath
            anim.duration = 0.32
            anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            waveFill.add(anim, forKey: "wave")
            waveStroke.add(anim, forKey: "wave")
        }

        waveFill.path = newPath
        waveStroke.path = newPath
    }

    // MARK: - 选中态

    @objc private func itemTapped(_ sender: UIButton) {
        guard sender.tag != selectedIndex else { return }
        selectedIndex = sender.tag
        applyWave(selected: sender.tag, animated: true)
        syncSelection(animated: true)
    }

    private func syncSelection(animated: Bool) {
        for (index, button) in itemButtons.enumerated() {
            let isSelected = index == selectedIndex
            let color = isSelected ? Theme.Color.androidAccent : Theme.Color.androidInactive

            let icon = button.viewWithTag(100) as? UIImageView
            icon?.image = UIImage(systemName: isSelected ? selectedIcons[index] : icons[index])
            icon?.tintColor = color
            (button.viewWithTag(200) as? UILabel)?.textColor = color

            // 选中的图标和文字整体上浮,坐进波浪的包里
            let transform = isSelected
                ? CGAffineTransform(translationX: 0, y: -6)
                : .identity

            if animated {
                UIView.animate(withDuration: 0.32, delay: 0, options: [.curveEaseInOut]) {
                    icon?.transform = transform
                    button.viewWithTag(200)?.transform = transform
                }
            } else {
                icon?.transform = transform
                button.viewWithTag(200)?.transform = transform
            }
        }
    }
}

// MARK: - 二级页面隐藏自绘底栏

extension RootTabBarController: UINavigationControllerDelegate {

    func navigationController(_ navigationController: UINavigationController,
                              willShow viewController: UIViewController,
                              animated: Bool) {
        // 根页面 = 主 Tab,保留底栏;任何 push 出来的页面都收起。
        let isRoot = navigationController.viewControllers.first === viewController
        customBar.isHidden = !isRoot
        navigationController.additionalSafeAreaInsets.bottom = isRoot ? barHeight : 0
    }
}
