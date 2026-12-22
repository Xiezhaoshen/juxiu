import UIKit

/// 房间扩展页的「空态 / 错误态」占位。
///
/// 接口失败必须让用户看到原因，而不是只留白或只弹一个一闪而过的 toast。
/// 这里同时提供重试按钮；列表为空时也用同一个视图，避免每个页面各写一套。
final class RoomExtrasNoticeView: UIView {

    var onRetry: (() -> Void)?

    private let messageLabel = UILabel()
    private let retryButton = UIButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear

        messageLabel.font = Theme.Font.footnote
        messageLabel.textColor = Theme.Color.textSecondary
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(messageLabel)

        retryButton.setTitle("重试", for: .normal)
        retryButton.titleLabel?.font = Theme.Font.footnote
        retryButton.setTitleColor(Theme.Color.brand, for: .normal)
        retryButton.addTarget(self, action: #selector(retryTapped), for: .touchUpInside)
        retryButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(retryButton)

        NSLayoutConstraint.activate([
            messageLabel.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            messageLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            messageLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),

            retryButton.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: 12),
            retryButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            retryButton.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ message: String, retryTitle: String? = "重试") {
        messageLabel.text = message
        retryButton.isHidden = (retryTitle == nil)
        if let retryTitle { retryButton.setTitle(retryTitle, for: .normal) }
        isHidden = false
    }

    func hide() {
        isHidden = true
    }

    @objc private func retryTapped() {
        onRetry?()
    }
}
