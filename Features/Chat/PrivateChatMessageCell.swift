import UIKit

/// 聊天气泡单元格。
///
/// 会话列表的样式是卡片,聊天行则要按左右区分发送方:
/// - 对方消息:头像在左、气泡在右
/// - 自己消息:气泡在左、头像在右
///
/// 气泡里只放文本或图片之一,用一个竖向 `UIStackView` 装,避免隐藏控件
/// 仍占用约束导致多出一块空白。
final class PrivateChatMessageCell: UITableViewCell {

    static let reuseID = "PrivateChatMessageCell"

    private static let maxBubbleWidth: CGFloat = 244
    private static let textFont = Theme.Font.body

    private let outerStack = UIStackView()
    private let timeLabel = UILabel()
    private let rowStack = UIStackView()
    private let avatarView = UIImageView()
    private let bubble = UIView()
    private let bubbleStack = UIStackView()

    private var bubbleWidthConstraint: NSLayoutConstraint!

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = .clear
        selectionStyle = .none

        outerStack.axis = .vertical
        outerStack.spacing = 4
        outerStack.alignment = .fill
        outerStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(outerStack)

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary
        timeLabel.textAlignment = .center
        outerStack.addArrangedSubview(timeLabel)

        rowStack.axis = .horizontal
        rowStack.spacing = 8
        rowStack.alignment = .top
        outerStack.addArrangedSubview(rowStack)

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 18
        avatarView.backgroundColor = Theme.Color.surfaceElevated

        bubble.layer.cornerRadius = 14
        bubble.clipsToBounds = true
        bubble.translatesAutoresizingMaskIntoConstraints = false

        bubbleStack.axis = .vertical
        bubbleStack.alignment = .fill
        bubbleStack.isLayoutMarginsRelativeArrangement = true
        bubbleStack.translatesAutoresizingMaskIntoConstraints = false
        bubble.addSubview(bubbleStack)

        bubbleWidthConstraint = bubble.widthAnchor.constraint(equalToConstant: 100)
        bubbleWidthConstraint.isActive = true

        NSLayoutConstraint.activate([
            outerStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            outerStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            outerStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            outerStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),

            avatarView.widthAnchor.constraint(equalToConstant: 36),
            avatarView.heightAnchor.constraint(equalToConstant: 36),

            bubbleStack.topAnchor.constraint(equalTo: bubble.topAnchor),
            bubbleStack.leadingAnchor.constraint(equalTo: bubble.leadingAnchor),
            bubbleStack.trailingAnchor.constraint(equalTo: bubble.trailingAnchor),
            bubbleStack.bottomAnchor.constraint(equalTo: bubble.bottomAnchor)
        ])

        bubble.setContentHuggingPriority(.required, for: .horizontal)
        bubble.setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    func configure(with message: PrivateChatMessage,
                   avatarURL: String?,
                   showTime: Bool) {
        timeLabel.text = ChatTimeFormatter.display(message.timestamp)
        timeLabel.isHidden = !showTime

        avatarView.setImage(url: avatarURL.flatMap(URL.init(string:)))
        bubble.backgroundColor = message.isSelf
            ? Theme.Color.androidAccent
            : Theme.Color.surfaceElevated

        bubbleStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        switch message.kind {
        case .text(let text):
            configureText(text, isSelf: message.isSelf)
        case .image(let remoteURL, let localPath):
            configureImage(remoteURL: remoteURL, localPath: localPath)
        }

        // 每次都重建行布局,避免复用单元格时上一轮的头像位置残留。
        rowStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(UILayoutPriority(1), for: .horizontal)

        if message.isSelf {
            rowStack.addArrangedSubview(spacer)
            rowStack.addArrangedSubview(bubble)
            rowStack.addArrangedSubview(avatarView)
        } else {
            rowStack.addArrangedSubview(avatarView)
            rowStack.addArrangedSubview(bubble)
            rowStack.addArrangedSubview(spacer)
        }
    }

    private func configureText(_ text: String, isSelf: Bool) {
        bubbleStack.directionalLayoutMargins = .init(top: 8, leading: 10, bottom: 8, trailing: 10)

        let label = UILabel()
        label.numberOfLines = 0
        label.font = Self.textFont
        label.textColor = isSelf ? UIColor(hex: 0x0A1F15) : Theme.Color.textPrimary
        label.text = text

        let availableWidth = Self.maxBubbleWidth - 20
        let measured = (text as NSString).boundingRect(
            with: CGSize(width: availableWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: Self.textFont],
            context: nil
        )
        let bubbleWidth = min(Self.maxBubbleWidth, max(48, ceil(measured.width) + 20))
        bubbleWidthConstraint.constant = bubbleWidth
        label.preferredMaxLayoutWidth = bubbleWidth - 20

        bubbleStack.addArrangedSubview(label)
    }

    private func configureImage(remoteURL: String?, localPath: String?) {
        bubbleStack.directionalLayoutMargins = .init(top: 4, leading: 4, bottom: 4, trailing: 4)

        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 10
        imageView.backgroundColor = Theme.Color.surface

        if let localPath, let image = UIImage(contentsOfFile: localPath) {
            imageView.image = image
        } else if let remoteURL, let url = URL(string: remoteURL) {
            imageView.setImage(url: url)
        } else {
            imageView.contentMode = .center
            imageView.tintColor = Theme.Color.textTertiary
            imageView.image = UIImage(systemName: "photo")
        }

        imageView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            imageView.widthAnchor.constraint(equalToConstant: 160),
            imageView.heightAnchor.constraint(equalToConstant: 160)
        ])
        bubbleWidthConstraint.constant = 168
        bubbleStack.addArrangedSubview(imageView)
    }
}
