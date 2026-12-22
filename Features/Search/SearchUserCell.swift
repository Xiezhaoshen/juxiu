import UIKit

/// 搜索用户结果行。
final class SearchUserCell: UITableViewCell {

    static let reuseID = "SearchUserCell"

    var onFollow: (() -> Void)?

    private let card = UIView()
    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let followButton = UIButton(type: .system)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onFollow = nil
        avatarView.image = nil
        nameLabel.text = nil
        subtitleLabel.text = nil
    }

    private func setup() {
        backgroundColor = .clear
        selectionStyle = .none

        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerMedium
        card.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(card)

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 22
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(avatarView)

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(nameLabel)

        subtitleLabel.font = Theme.Font.caption
        subtitleLabel.textColor = Theme.Color.textTertiary
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(subtitleLabel)

        followButton.titleLabel?.font = Theme.Font.footnote
        followButton.layer.cornerRadius = 15
        followButton.clipsToBounds = true
        followButton.addTarget(self, action: #selector(followTapped), for: .touchUpInside)
        followButton.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(followButton)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),

            avatarView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            avatarView.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 44),
            avatarView.heightAnchor.constraint(equalToConstant: 44),

            nameLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: followButton.leadingAnchor, constant: -8),

            subtitleLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: followButton.leadingAnchor, constant: -8),

            followButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            followButton.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            followButton.widthAnchor.constraint(equalToConstant: 84),
            followButton.heightAnchor.constraint(equalToConstant: 30)
        ])
    }

    func configure(with user: SearchUser) {
        nameLabel.text = user.nickname
        subtitleLabel.text = user.subtitle.isEmpty ? (user.showId ?? "") : user.subtitle
        avatarView.setImage(url: user.avatar.flatMap(URL.init(string:)))

        followButton.setTitle(user.followTitle, for: .normal)
        let following = user.isFollowing == true
        followButton.backgroundColor = following ? Theme.Color.surfaceElevated : Theme.Color.brand
        followButton.setTitleColor(following ? Theme.Color.textSecondary : .white, for: .normal)
    }

    @objc private func followTapped() {
        onFollow?()
    }
}
