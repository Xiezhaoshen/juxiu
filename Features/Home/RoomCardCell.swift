import UIKit

/// 首页房间卡片。
///
/// 对齐安卓样式（`ui-home-current.png`）：
/// 封面铺满、四角叠徽章 —— 左上「音频/视频」角标、右上「N人」胶囊、
/// 左下房间名、右下热度。这和「左图右文」的列表行是两种东西，
/// 所以用独立的 CollectionView Cell。
final class RoomCardCell: UICollectionViewCell {

    static let reuseID = "RoomCardCell"

    private let coverView = UIImageView()
    private let dimView = UIView()
    private let typeBadge = UILabel()
    private let countBadge = UILabel()
    private let titleLabel = UILabel()
    private let hotBadge = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        contentView.layer.cornerRadius = 12
        contentView.layer.masksToBounds = true
        contentView.backgroundColor = UIColor(white: 1, alpha: 0.06)

        coverView.contentMode = .scaleAspectFill
        coverView.clipsToBounds = true
        coverView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(coverView)

        // 底部压一层渐变遮罩，保证白字在亮封面上也读得清
        dimView.backgroundColor = UIColor(white: 0, alpha: 0.22)
        dimView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(dimView)

        typeBadge.font = Theme.Font.caption
        typeBadge.textAlignment = .center
        typeBadge.textColor = UIColor(hex: 0x1A2B12)
        typeBadge.backgroundColor = Theme.Color.androidBadgeAudio
        typeBadge.layer.cornerRadius = 4
        typeBadge.layer.masksToBounds = true
        typeBadge.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(typeBadge)

        countBadge.font = Theme.Font.caption
        countBadge.textColor = .white
        countBadge.textAlignment = .center
        countBadge.backgroundColor = Theme.Color.androidScrim
        countBadge.layer.cornerRadius = 9
        countBadge.layer.masksToBounds = true
        countBadge.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(countBadge)

        titleLabel.font = UIFont.systemFont(ofSize: 17, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        hotBadge.font = Theme.Font.caption
        hotBadge.textColor = .white
        hotBadge.textAlignment = .center
        hotBadge.backgroundColor = Theme.Color.androidScrim
        hotBadge.layer.cornerRadius = 9
        hotBadge.layer.masksToBounds = true
        hotBadge.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(hotBadge)

        NSLayoutConstraint.activate([
            coverView.topAnchor.constraint(equalTo: contentView.topAnchor),
            coverView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            coverView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            coverView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            dimView.topAnchor.constraint(equalTo: contentView.topAnchor),
            dimView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            dimView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            dimView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            typeBadge.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 6),
            typeBadge.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            typeBadge.heightAnchor.constraint(equalToConstant: 18),
            typeBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),

            countBadge.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -6),
            countBadge.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            countBadge.heightAnchor.constraint(equalToConstant: 18),
            countBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 42),

            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            titleLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: hotBadge.leadingAnchor, constant: -6),

            hotBadge.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -6),
            hotBadge.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            hotBadge.heightAnchor.constraint(equalToConstant: 18),
            hotBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 34)
        ])
    }

    func configure(with room: RoomSummary) {
        coverView.setImage(url: room.cover.flatMap(URL.init(string:)))

        // 安卓枚举(见 CreateChatRoomFragment):1=视频直播 2=音频 3=小窝 4=KTV
        // 之前用 `!= 1` 判断,把所有非视频房都写成「小窝」,是错的。
        switch room.roomType {
        case 2:
            typeBadge.text = " 音频 "
            typeBadge.backgroundColor = Theme.Color.androidBadgeAudio
        case 3:
            typeBadge.text = " 小窝 "
            typeBadge.backgroundColor = UIColor(hex: 0x7EF7A5)
        case 4:
            typeBadge.text = " KTV "
            typeBadge.backgroundColor = UIColor(hex: 0x9B8CFF)
        default:
            typeBadge.text = " 直播 "
            typeBadge.backgroundColor = Theme.Color.androidBadgeAudio
        }

        countBadge.text = " \(room.onlineCount)人 "
        // 安卓卡片左下角是**主播昵称**,不是房间标题
        titleLabel.text = room.anchorName.isEmpty ? room.id : room.anchorName
        hotBadge.text = " 🔥\(room.onlineCount) "
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        coverView.image = nil
        titleLabel.text = nil
        typeBadge.text = nil
        countBadge.text = nil
        hotBadge.text = nil
    }
}
