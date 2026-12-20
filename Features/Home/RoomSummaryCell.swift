import UIKit

final class RoomSummaryCell: UITableViewCell {

    static let reuseID = "RoomSummaryCell"

    private let coverView = UIImageView()
    private let liveBadge = UILabel()
    private let titleLabel = UILabel()
    private let anchorLabel = UILabel()
    private let onlineLabel = UILabel()
    private let tagLabel = UILabel()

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
        contentView.backgroundColor = Theme.Color.surface
        contentView.layer.cornerRadius = Theme.Metric.cornerMedium
        contentView.layer.masksToBounds = true

        coverView.contentMode = .scaleAspectFill
        coverView.clipsToBounds = true
        coverView.backgroundColor = Theme.Color.surfaceElevated
        coverView.layer.cornerRadius = Theme.Metric.cornerSmall
        coverView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(coverView)

        liveBadge.text = "LIVE"
        liveBadge.font = UIFont.systemFont(ofSize: 9, weight: .heavy)
        liveBadge.textColor = .white
        liveBadge.backgroundColor = Theme.Color.live
        liveBadge.textAlignment = .center
        liveBadge.layer.cornerRadius = 3
        liveBadge.layer.masksToBounds = true
        liveBadge.translatesAutoresizingMaskIntoConstraints = false
        coverView.addSubview(liveBadge)

        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.numberOfLines = 2
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        anchorLabel.font = Theme.Font.caption
        anchorLabel.textColor = Theme.Color.textSecondary
        anchorLabel.translatesAutoresizingMaskIntoConstraints = false

        onlineLabel.font = Theme.Font.number
        onlineLabel.textColor = Theme.Color.textTertiary
        onlineLabel.translatesAutoresizingMaskIntoConstraints = false

        tagLabel.font = Theme.Font.caption
        tagLabel.textColor = Theme.Color.brand
        tagLabel.backgroundColor = Theme.Color.brand.withAlphaComponent(0.14)
        tagLabel.textAlignment = .center
        tagLabel.layer.cornerRadius = 3
        tagLabel.layer.masksToBounds = true
        tagLabel.translatesAutoresizingMaskIntoConstraints = false

        let textStack = UIStackView(arrangedSubviews: [titleLabel, anchorLabel, onlineLabel])
        textStack.axis = .vertical
        textStack.spacing = 4
        textStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(textStack)
        contentView.addSubview(tagLabel)

        NSLayoutConstraint.activate([
            coverView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 10),
            coverView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            coverView.widthAnchor.constraint(equalToConstant: 108),
            coverView.heightAnchor.constraint(equalToConstant: 76),

            liveBadge.topAnchor.constraint(equalTo: coverView.topAnchor, constant: 4),
            liveBadge.leadingAnchor.constraint(equalTo: coverView.leadingAnchor, constant: 4),
            liveBadge.widthAnchor.constraint(equalToConstant: 32),
            liveBadge.heightAnchor.constraint(equalToConstant: 14),

            textStack.leadingAnchor.constraint(equalTo: coverView.trailingAnchor, constant: 12),
            textStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            textStack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),

            tagLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            tagLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            tagLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 64),
            tagLabel.heightAnchor.constraint(equalToConstant: 16)
        ])

        contentView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Theme.Metric.horizontalInset).isActive = true
        contentView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Theme.Metric.horizontalInset).isActive = true
        contentView.topAnchor.constraint(equalTo: topAnchor, constant: 4).isActive = true
        contentView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4).isActive = true
    }

    func configure(with room: RoomSummary) {
        titleLabel.text = room.title
        anchorLabel.text = room.anchorName.isEmpty ? "主播" : room.anchorName
        onlineLabel.text = "\(room.onlineCount) 人在看"

        liveBadge.isHidden = !room.isLive
        liveBadge.backgroundColor = room.roomType >= 2 ? Theme.Color.gold : Theme.Color.live
        liveBadge.text = room.roomType >= 2 ? "语音" : "LIVE"

        if let tag = room.tagName, !tag.isEmpty {
            tagLabel.text = " \(tag) "
            tagLabel.isHidden = false
        } else {
            tagLabel.isHidden = true
        }

        if let cover = room.cover {
            coverView.setImage(url: URL(string: cover))
        } else {
            coverView.image = nil
        }
    }
}
