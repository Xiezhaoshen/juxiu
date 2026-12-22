import UIKit

/// 用户列表行:头像 / 昵称 / 副标题 / 右侧动作按钮。
///
/// 复用于:
/// - 我的关注、我的粉丝(`MyAttentionActivity`)
/// - 谁看过我(`MyVisitorActivity`)
/// - 搜索好友(`SearchFriendsMessageActivity`)
/// - 挚友 / 拍拍关系列表
final class SocialUserCell: UITableViewCell {

    static let reuseID = "SocialUserCell"

    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let actionButton = UIButton(type: .system)

    private var actionWidthConstraint: NSLayoutConstraint?

    var onAction: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = .clear
        contentView.backgroundColor = Theme.Color.surface
        selectionStyle = .default

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 23
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(avatarView)

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.numberOfLines = 1
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        subtitleLabel.font = Theme.Font.caption
        subtitleLabel.textColor = Theme.Color.textTertiary
        subtitleLabel.numberOfLines = 1
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(subtitleLabel)

        actionButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        actionButton.layer.cornerRadius = 14
        actionButton.clipsToBounds = true
        actionButton.addTarget(self, action: #selector(actionTapped), for: .touchUpInside)
        actionButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(actionButton)

        let width = actionButton.widthAnchor.constraint(equalToConstant: 78)
        actionWidthConstraint = width

        NSLayoutConstraint.activate([
            avatarView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            avatarView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 46),
            avatarView.heightAnchor.constraint(equalToConstant: 46),

            nameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: actionButton.leadingAnchor, constant: -8),

            subtitleLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: actionButton.leadingAnchor, constant: -8),

            actionButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            actionButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            actionButton.heightAnchor.constraint(equalToConstant: 28),
            width
        ])
    }

    func configure(user: SocialUser,
                   subtitle: String? = nil,
                   actionTitle: String? = nil,
                   actionIsPrimary: Bool = true) {
        avatarView.setImage(url: user.avatar.flatMap(URL.init(string:)))
        nameLabel.text = user.nickname
        let text = subtitle ?? user.subtitle
        subtitleLabel.text = text
        subtitleLabel.isHidden = text.isEmpty

        let title = actionTitle ?? ""
        actionButton.setTitle(title, for: .normal)
        actionButton.isHidden = title.isEmpty
        actionButton.isEnabled = !title.isEmpty
        actionWidthConstraint?.constant = title.isEmpty ? 0 : 78

        if actionIsPrimary {
            actionButton.backgroundColor = Theme.Color.brand
            actionButton.setTitleColor(.white, for: .normal)
        } else {
            actionButton.backgroundColor = Theme.Color.surfaceElevated
            actionButton.setTitleColor(Theme.Color.textSecondary, for: .normal)
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        avatarView.image = nil
        onAction = nil
        actionButton.isHidden = true
    }

    @objc private func actionTapped() {
        onAction?()
    }
}

/// 挚友申请行。
///
/// 对应 Android `FriendApplyAdapter` 的 `item_friend_notice`:
/// 头像 / 昵称 / 「邀请您成为 CP」/ 礼物名 / 状态或同意拒绝按钮。
final class FriendApplyCell: UITableViewCell {

    static let reuseID = "FriendApplyCell"

    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let inviteLabel = UILabel()
    private let goodsLabel = UILabel()
    private let statusLabel = UILabel()
    private let bottomRow = UIStackView()
    private let agreeButton = UIButton(type: .system)
    private let refuseButton = UIButton(type: .system)

    var onAgree: (() -> Void)?
    var onRefuse: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = .clear
        contentView.backgroundColor = Theme.Color.surface
        selectionStyle = .none

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 22
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        avatarView.widthAnchor.constraint(equalToConstant: 44).isActive = true
        avatarView.heightAnchor.constraint(equalToConstant: 44).isActive = true

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.numberOfLines = 1

        inviteLabel.font = Theme.Font.footnote
        inviteLabel.textColor = Theme.Color.textSecondary
        inviteLabel.numberOfLines = 1

        goodsLabel.font = Theme.Font.caption
        goodsLabel.textColor = Theme.Color.textTertiary
        goodsLabel.numberOfLines = 1

        let textStack = UIStackView(arrangedSubviews: [nameLabel, inviteLabel, goodsLabel])
        textStack.axis = .vertical
        textStack.spacing = 5

        let topRow = UIStackView(arrangedSubviews: [avatarView, textStack])
        topRow.axis = .horizontal
        topRow.spacing = 12
        topRow.alignment = .center

        statusLabel.font = Theme.Font.footnote
        statusLabel.textColor = Theme.Color.textTertiary
        statusLabel.setContentHuggingPriority(.required, for: .horizontal)

        configureActionButton(agreeButton, title: "同意", background: Theme.Color.brand, titleColor: .white)
        agreeButton.addTarget(self, action: #selector(agreeTapped), for: .touchUpInside)
        configureActionButton(refuseButton, title: "拒绝", background: Theme.Color.surfaceElevated,
                              titleColor: Theme.Color.textSecondary)
        refuseButton.addTarget(self, action: #selector(refuseTapped), for: .touchUpInside)

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        bottomRow.axis = .horizontal
        bottomRow.spacing = 8
        bottomRow.alignment = .center
        bottomRow.addArrangedSubview(statusLabel)
        bottomRow.addArrangedSubview(spacer)
        bottomRow.addArrangedSubview(refuseButton)
        bottomRow.addArrangedSubview(agreeButton)

        let contentStack = UIStackView(arrangedSubviews: [topRow, bottomRow])
        contentStack.axis = .vertical
        contentStack.spacing = 10
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            contentStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            contentStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            contentStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -14)
        ])
    }

    private func configureActionButton(_ button: UIButton,
                                       title: String,
                                       background: UIColor,
                                       titleColor: UIColor) {
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.footnote
        button.setTitleColor(titleColor, for: .normal)
        button.backgroundColor = background
        button.layer.cornerRadius = 14
        button.widthAnchor.constraint(equalToConstant: 64).isActive = true
        button.heightAnchor.constraint(equalToConstant: 28).isActive = true
    }

    func configure(item: FriendApplyItem, listType: FriendApplyListType) {
        avatarView.setImage(url: item.userAvatar.flatMap(URL.init(string:)))
        nameLabel.text = item.userName
        inviteLabel.text = item.inviteText(for: listType)

        if let goods = item.goodsName, !goods.isEmpty {
            goodsLabel.text = "礼物：\(goods)"
            goodsLabel.isHidden = false
        } else {
            goodsLabel.isHidden = true
        }

        switch listType {
        case .sent:
            // Android 对「我发出的」整块隐藏状态区。
            bottomRow.isHidden = true
            statusLabel.text = nil

        case .received:
            if item.isPending {
                bottomRow.isHidden = false
                statusLabel.isHidden = true
                agreeButton.isHidden = false
                refuseButton.isHidden = false
            } else {
                bottomRow.isHidden = false
                statusLabel.isHidden = false
                statusLabel.text = item.statusText
                statusLabel.textColor = item.applyStatus == 2
                    ? UIColor(hex: 0xFF6F6F)
                    : Theme.Color.textTertiary
                agreeButton.isHidden = true
                refuseButton.isHidden = true
            }
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        avatarView.image = nil
        onAgree = nil
        onRefuse = nil
        bottomRow.isHidden = true
        statusLabel.text = nil
    }

    @objc private func agreeTapped() {
        onAgree?()
    }

    @objc private func refuseTapped() {
        onRefuse?()
    }
}
