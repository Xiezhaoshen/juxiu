import UIKit

/// 通用菜单列表。
///
/// 设置、个人中心、钱包都用同一种「一行一个入口 + 右侧副标题 + 箭头」的结构。
/// 之前个人中心手写了一遍,设置页再手写一遍就成了我在报告里批评 Android 的
/// 「同一个东西三份实现」。从这一轮起统一用这个组件。
final class MenuListView: UIView {

    struct Item {
        let title: String
        /// 右侧灰色副标题(如「已绑定」「版本 1.2.5」)
        let value: String?
        /// 危险操作(退出登录、注销账号)标红
        let isDestructive: Bool
        /// 是否显示右侧箭头
        let showsChevron: Bool

        init(title: String,
             value: String? = nil,
             isDestructive: Bool = false,
             showsChevron: Bool = true) {
            self.title = title
            self.value = value
            self.isDestructive = isDestructive
            self.showsChevron = showsChevron
        }
    }

    var onSelect: ((Int) -> Void)?

    private let stack = UIStackView()
    private(set) var items: [Item]

    init(items: [Item]) {
        self.items = items
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = Theme.Color.surface
        layer.cornerRadius = Theme.Metric.cornerLarge
        clipsToBounds = true

        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        rebuild()
    }

    /// 更新某一行的右侧文案(例如密码修改成功后把「未设置」改成「已设置」)
    func updateValue(_ value: String?, at index: Int) {
        guard items.indices.contains(index) else { return }
        let old = items[index]
        items[index] = Item(title: old.title,
                            value: value,
                            isDestructive: old.isDestructive,
                            showsChevron: old.showsChevron)
        rebuild()
    }

    private func rebuild() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        for (index, item) in items.enumerated() {
            stack.addArrangedSubview(makeRow(item, index: index))

            if index < items.count - 1 {
                stack.addArrangedSubview(makeSeparator())
            }
        }
    }

    private func makeRow(_ item: Item, index: Int) -> UIButton {
        let button = UIButton(type: .system)
        button.tag = index
        button.addTarget(self, action: #selector(rowTapped(_:)), for: .touchUpInside)
        button.heightAnchor.constraint(equalToConstant: 52).isActive = true

        let title = UILabel()
        title.text = item.title
        title.font = Theme.Font.body
        title.textColor = item.isDestructive ? Theme.Color.live : Theme.Color.textPrimary
        title.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(title)

        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 16),
            title.centerYAnchor.constraint(equalTo: button.centerYAnchor)
        ])

        var rightAnchor = button.trailingAnchor

        if item.showsChevron {
            let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
            chevron.tintColor = Theme.Color.textTertiary
            chevron.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(chevron)
            NSLayoutConstraint.activate([
                chevron.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -16),
                chevron.centerYAnchor.constraint(equalTo: button.centerYAnchor),
                chevron.widthAnchor.constraint(equalToConstant: 12)
            ])
            rightAnchor = chevron.leadingAnchor
        }

        if let value = item.value {
            let label = UILabel()
            label.text = value
            label.font = Theme.Font.caption
            label.textColor = Theme.Color.textTertiary
            label.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(label)
            NSLayoutConstraint.activate([
                label.trailingAnchor.constraint(equalTo: rightAnchor, constant: item.showsChevron ? -8 : -16),
                label.centerYAnchor.constraint(equalTo: button.centerYAnchor),
                label.leadingAnchor.constraint(greaterThanOrEqualTo: title.trailingAnchor, constant: 8)
            ])
        }

        return button
    }

    private func makeSeparator() -> UIView {
        let wrapper = UIView()
        let line = UIView()
        line.backgroundColor = Theme.Color.separator
        line.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(line)

        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 16),
            line.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor),
            line.topAnchor.constraint(equalTo: wrapper.topAnchor),
            line.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor),
            line.heightAnchor.constraint(equalToConstant: 0.5)
        ])

        return wrapper
    }

    @objc private func rowTapped(_ sender: UIButton) {
        onSelect?(sender.tag)
    }
}
