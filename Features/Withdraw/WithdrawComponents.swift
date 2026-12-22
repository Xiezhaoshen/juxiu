import UIKit

/// 提现这几页共用的基础控件样式。
enum WithdrawUI {

    static func textField(placeholder: String,
                          keyboard: UIKeyboardType = .default) -> UITextField {
        let field = UITextField()
        field.keyboardType = keyboard
        field.font = Theme.Font.body
        field.textColor = Theme.Color.textPrimary
        field.backgroundColor = Theme.Color.surface
        field.layer.cornerRadius = Theme.Metric.cornerMedium
        field.translatesAutoresizingMaskIntoConstraints = false
        field.heightAnchor.constraint(equalToConstant: 48).isActive = true
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        field.leftViewMode = .always
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
        return field
    }

    static func primaryButton(title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.title
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = Theme.Color.brand
        button.layer.cornerRadius = 24
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 48).isActive = true
        return button
    }

    static func secondaryButton(title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.bodyMedium
        button.setTitleColor(Theme.Color.textPrimary, for: .normal)
        button.backgroundColor = Theme.Color.surface
        button.layer.cornerRadius = 22
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return button
    }

    static func numericKeyboardToolbar(target: Any, action: Selector) -> UIToolbar {
        let toolbar = UIToolbar()
        toolbar.barStyle = .black
        toolbar.barTintColor = Theme.Color.surface
        toolbar.tintColor = Theme.Color.androidAccent
        toolbar.sizeToFit()
        toolbar.items = [
            UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil),
            UIBarButtonItem(title: "完成", style: .done, target: target, action: action)
        ]
        return toolbar
    }

    static func sectionTitle(_ text: String) -> UILabel {
        let label = UILabel()
        label.font = Theme.Font.footnote
        label.textColor = Theme.Color.textSecondary
        label.text = text
        return label
    }
}

/// 提现方式一行(支付宝 / 微信 / 银行卡)。
///
/// 安卓用 RadioButton + CheckView; iOS 用 `UIControl.isSelected`
/// 控制高亮和右侧勾选，交互形态保持一致。
final class WithdrawMethodRow: UIControl {

    let method: WithdrawMethod

    private let badgeLabel = UILabel()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let checkView = UIImageView()
    private let stack = UIStackView()

    init(method: WithdrawMethod) {
        self.method = method
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isSelected: Bool {
        didSet { updateSelection() }
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.75 : 1 }
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = Theme.Color.surface
        layer.cornerRadius = Theme.Metric.cornerMedium
        layer.borderWidth = 1
        layer.borderColor = UIColor.clear.cgColor

        badgeLabel.textAlignment = .center
        badgeLabel.font = UIFont.systemFont(ofSize: 16, weight: .bold)
        badgeLabel.textColor = .white
        badgeLabel.layer.cornerRadius = 18
        badgeLabel.layer.masksToBounds = true
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        badgeLabel.widthAnchor.constraint(equalToConstant: 36).isActive = true
        badgeLabel.heightAnchor.constraint(equalToConstant: 36).isActive = true

        switch method {
        case .alipay:
            badgeLabel.text = "支"
            badgeLabel.backgroundColor = UIColor(hex: 0x1677FF)
        case .wechat:
            badgeLabel.text = "微"
            badgeLabel.backgroundColor = UIColor(hex: 0x07C160)
        case .bank:
            badgeLabel.text = "卡"
            badgeLabel.backgroundColor = UIColor(hex: 0xD99A1A)
        }

        titleLabel.text = method.title
        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        subtitleLabel.font = Theme.Font.caption
        subtitleLabel.textColor = Theme.Color.textTertiary
        subtitleLabel.numberOfLines = 1
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        let textStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        textStack.axis = .vertical
        textStack.spacing = 2
        textStack.alignment = .leading

        checkView.contentMode = .scaleAspectFit
        checkView.translatesAutoresizingMaskIntoConstraints = false
        checkView.widthAnchor.constraint(equalToConstant: 22).isActive = true
        checkView.heightAnchor.constraint(equalToConstant: 22).isActive = true

        stack.axis = .horizontal
        stack.spacing = 10
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.isUserInteractionEnabled = false
        stack.addArrangedSubview(badgeLabel)
        stack.addArrangedSubview(textStack)
        stack.addArrangedSubview(checkView)
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 64),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        updateSelection()
    }

    func setSubtitle(_ text: String) {
        subtitleLabel.text = text
    }

    private func updateSelection() {
        checkView.image = UIImage(systemName: isSelected ? "checkmark.circle.fill" : "circle")
        checkView.tintColor = isSelected ? Theme.Color.androidAccent : Theme.Color.textTertiary
        layer.borderColor = (isSelected
            ? Theme.Color.androidAccent.withAlphaComponent(0.8)
            : UIColor.clear).cgColor
    }
}
