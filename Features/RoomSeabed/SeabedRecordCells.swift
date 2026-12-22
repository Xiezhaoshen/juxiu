import UIKit

/// 消费记录行：时间 / 点亮生物 / 中奖状态 / 本轮下注明细 / 奖励。
final class SeabedConsumeRecordCell: UITableViewCell {

    static let reuseID = "SeabedConsumeRecordCell"

    private let cardView = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let timeLabel = UILabel()
    private let statusLabel = UILabel()
    private let betsLabel = UILabel()
    private let rewardLabel = UILabel()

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
        contentView.backgroundColor = .clear
        accessibilityIdentifier = "SeabedConsumeRecordCell"

        cardView.backgroundColor = Theme.Color.surface
        cardView.layer.cornerRadius = 12
        cardView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(cardView)

        iconView.contentMode = .scaleAspectFit
        iconView.clipsToBounds = true
        iconView.layer.cornerRadius = 8
        iconView.backgroundColor = Theme.Color.surfaceElevated
        iconView.image = UIImage(systemName: "sparkles")
        iconView.tintColor = Theme.Color.textTertiary
        iconView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary

        statusLabel.font = Theme.Font.caption
        statusLabel.textColor = Theme.Color.gold
        statusLabel.setContentHuggingPriority(.required, for: .horizontal)
        statusLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let titleStack = UIStackView(arrangedSubviews: [titleLabel, timeLabel])
        titleStack.axis = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 2

        let topRow = UIStackView(arrangedSubviews: [iconView, titleStack, statusLabel])
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = 10

        betsLabel.font = Theme.Font.footnote
        betsLabel.textColor = Theme.Color.textSecondary
        betsLabel.numberOfLines = 0

        rewardLabel.font = Theme.Font.footnote
        rewardLabel.textColor = Theme.Color.gold
        rewardLabel.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [topRow, betsLabel, rewardLabel])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(stack)

        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 48),
            iconView.heightAnchor.constraint(equalToConstant: 48),

            cardView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            stack.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -12),
            stack.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -12)
        ])
    }

    func configure(record: SeabedConsumeRecord) {
        accessibilityIdentifier = record.logId.isEmpty ? "SeabedConsumeRecordCell" : record.logId
        titleLabel.text = "本轮点亮：\(record.lightSeabedName ?? "未揭晓")"
        timeLabel.text = record.time.isEmpty ? " " : record.time
        statusLabel.text = SeabedFormatter.consumeStatusText(record.isWin)

        switch record.isWin {
        case 1:
            statusLabel.textColor = Theme.Color.gold
        case 2:
            statusLabel.textColor = Theme.Color.textSecondary
        case 3:
            statusLabel.textColor = Theme.Color.gold
        default:
            statusLabel.textColor = Theme.Color.textTertiary
        }

        iconView.setImage(url: record.lightSeabedImage.flatMap(URL.init(string:)),
                          placeholder: UIImage(systemName: "sparkles"))

        let betLines = record.seabedList.map { "\($0.seabedName) -\($0.dewNum)" }
        if betLines.isEmpty {
            betsLabel.text = "本轮无下注明细"
        } else {
            betsLabel.text = "共消耗 \(record.dewNum) 露珠\n" + betLines.joined(separator: "\n")
        }

        if record.isWin == 1 {
            let goodsText = record.rewardGoodsList
                .map { "\($0.goodsName) ×\($0.goodsNum)" }
                .joined(separator: "、")
            let base = "获得 \(record.rewardIntegralNum) 星币"
            rewardLabel.text = goodsText.isEmpty ? base : "\(base) · \(goodsText)"
            rewardLabel.isHidden = false
        } else {
            rewardLabel.text = nil
            rewardLabel.isHidden = true
        }
    }
}

/// 探险记录行：开奖时间 + 开奖生物。
final class SeabedExploreRecordCell: UITableViewCell {

    static let reuseID = "SeabedExploreRecordCell"

    private let cardView = UIView()
    private let iconView = UIImageView()
    private let nameLabel = UILabel()
    private let timeLabel = UILabel()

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
        contentView.backgroundColor = .clear
        accessibilityIdentifier = "SeabedExploreRecordCell"

        cardView.backgroundColor = Theme.Color.surface
        cardView.layer.cornerRadius = 12
        cardView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(cardView)

        iconView.contentMode = .scaleAspectFit
        iconView.clipsToBounds = true
        iconView.layer.cornerRadius = 8
        iconView.backgroundColor = Theme.Color.surfaceElevated
        iconView.image = UIImage(systemName: "fish")
        iconView.tintColor = Theme.Color.textTertiary
        iconView.translatesAutoresizingMaskIntoConstraints = false

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.numberOfLines = 1
        nameLabel.lineBreakMode = .byTruncatingTail

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary

        let infoStack = UIStackView(arrangedSubviews: [nameLabel, timeLabel])
        infoStack.axis = .vertical
        infoStack.alignment = .leading
        infoStack.spacing = 2

        let row = UIStackView(arrangedSubviews: [iconView, infoStack])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(row)

        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 48),
            iconView.heightAnchor.constraint(equalToConstant: 48),

            cardView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            row.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 10),
            row.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -10),
            row.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -12)
        ])
    }

    func configure(record: SeabedExploreRecord) {
        accessibilityIdentifier = record.id.isEmpty ? "SeabedExploreRecordCell" : record.id
        nameLabel.text = record.seabedName.isEmpty ? "未知海洋生物" : record.seabedName
        timeLabel.text = record.time.isEmpty ? " " : record.time
        iconView.setImage(url: record.seabedImage.flatMap(URL.init(string:)),
                          placeholder: UIImage(systemName: "fish"))
    }
}
