import UIKit

/// 礼物连击横幅。
///
/// 只做渲染,所有规则(3 秒窗口 / 5 秒展示 / 最多 5 条 / 淘汰最旧)都在
/// `GiftComboQueue` 里,并且有单元测试覆盖。
/// 这样「礼物数字不对」这类线上事故可以在没有 UI 的情况下被发现。
final class GiftBannerView: UIView {

    private let stackView = UIStackView()
    private var queue: GiftComboQueue?

    override init(frame: CGRect) {
        super.init(frame: frame)

        stackView.axis = .vertical
        stackView.spacing = 6
        stackView.alignment = .leading
        stackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: topAnchor),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            stackView.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor)
        ])

        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 绑定

    func bind(to queue: GiftComboQueue) {
        self.queue = queue

        queue.onChange = { [weak self] items in
            self?.render(items)
        }

        queue.onPlayAnimation = { [weak self] event in
            self?.playAnimation(for: event)
        }

        render(queue.items)
    }

    // MARK: - 渲染

    private func render(_ items: [GiftComboQueue.Item]) {
        // 只重建有变化的行会复杂得多,这里条数上限只有 5,整体重建足够便宜
        stackView.arrangedSubviews.forEach {
            $0.removeFromSuperview()
        }

        for item in items {
            let row = GiftBannerRow()
            row.configure(with: item)
            stackView.addArrangedSubview(row)

            // 新出现的一行做一个轻微的入场动画
            row.alpha = 0
            row.transform = CGAffineTransform(translationX: -12, y: 0)
            UIView.animate(withDuration: 0.2) {
                row.alpha = 1
                row.transform = .identity
            }
        }
    }

    private func playAnimation(for event: GiftComboQueue.GiftEvent) {
        guard let urlString = event.animationURL,
              let url = URL(string: urlString) else { return }

        let container = UIView()
        container.frame = bounds
        container.isUserInteractionEnabled = false
        addSubview(container)

        GiftAnimator.shared.play(url: url, in: container) { _ in
            container.removeFromSuperview()
        }
    }
}

// MARK: - 单行

private final class GiftBannerRow: UIView {

    private let avatarView = UIImageView()
    private let contentLabel = UILabel()
    private let iconView = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)

        backgroundColor = UIColor.black.withAlphaComponent(0.42)
        layer.cornerRadius = 14
        layer.masksToBounds = true

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 11
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(avatarView)

        contentLabel.font = Theme.Font.caption
        contentLabel.numberOfLines = 1
        contentLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(contentLabel)

        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 30),

            avatarView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            avatarView.centerYAnchor.constraint(equalTo: centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 22),
            avatarView.heightAnchor.constraint(equalToConstant: 22),

            contentLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 6),
            contentLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            iconView.leadingAnchor.constraint(equalTo: contentLabel.trailingAnchor, constant: 4),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 20),
            iconView.heightAnchor.constraint(equalToConstant: 20),
            iconView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with item: GiftComboQueue.Item) {
        let text = NSMutableAttributedString()

        text.append(NSAttributedString(string: item.event.senderName, attributes: [
            .foregroundColor: Theme.Color.gold,
            .font: Theme.Font.caption
        ]))
        text.append(NSAttributedString(string: " 送给 \(item.event.recipientName) ", attributes: [
            .foregroundColor: UIColor.white.withAlphaComponent(0.85),
            .font: Theme.Font.caption
        ]))
        text.append(NSAttributedString(string: item.event.giftName, attributes: [
            .foregroundColor: Theme.Color.brand,
            .font: Theme.Font.caption
        ]))
        text.append(NSAttributedString(string: " ×\(item.count)", attributes: [
            .foregroundColor: Theme.Color.gold,
            .font: UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        ]))

        contentLabel.attributedText = text

        if let icon = item.event.giftIconURL {
            iconView.setImage(url: URL(string: icon))
        }
    }
}
