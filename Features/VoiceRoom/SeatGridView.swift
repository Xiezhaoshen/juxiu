import UIKit

/// 麦位视图。
///
/// **一套视图替代 Android 的 4 套 Adapter。**
///
/// Android 端 `Wheat9Adapter`(804 行)、`Wheat9AuctionAdapter`(608 行)、
/// `Wheat9KtvDefaultAdapter`(643 行)、`Wheat9DefaultAdapter`(473 行)
/// 结构几乎相同,差异只在「拍卖房要显示出价」「KTV 房要显示演唱态」这类小地方。
///
/// 这里用「一个 Cell + 能力开关」表达差异:
/// - `hasAuction` → 显示拍卖角标
/// - `hasKtv` → 显示演唱角标
/// - `hasPlanet` → 后续接牵手关系线
/// 视图不做 `if roomType == 100` 这类判断,由 `RoomAbility` 驱动。
final class SeatGridView: UIView {

    private let containerStack = UIStackView()
    private var ability: RoomAbility
    private var collection: SeatCollection
    private var cells: [SeatCell] = []
    private(set) var applyState: SeatApplyState = .idle

    /// 点击麦位(空麦 = 申请上麦,有人 = 看资料)
    var onSeatTapped: ((SeatModel) -> Void)?
    /// 长按麦位(房主/管理 → 弹管理面板;观众 → 看资料)
    var onSeatLongPressed: ((SeatModel) -> Void)?

    init(ability: RoomAbility, seats: [SeatModel] = []) {
        self.ability = ability
        self.collection = SeatCollection(seats: seats, seatCount: ability.seatCount)
        super.init(frame: .zero)
        setup()
        rebuild()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 布局

    private func setup() {
        containerStack.axis = .vertical
        containerStack.distribution = .fillEqually
        containerStack.spacing = 8
        containerStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(containerStack)

        NSLayoutConstraint.activate([
            containerStack.topAnchor.constraint(equalTo: topAnchor),
            containerStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            containerStack.trailingAnchor.constraint(equalTo: trailingAnchor),
            containerStack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    /// 列数:2 麦用 2 列,其余一律 3 列(9 麦 = 3×3,与 Android 一致)
    private var columns: Int {
        ability.seatCount == 2 ? 2 : 3
    }

    private func rebuild() {
        containerStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        cells.removeAll()

        guard ability.seatCount > 0 else {
            isHidden = true
            return
        }
        isHidden = false

        let rows = Int(ceil(Double(ability.seatCount) / Double(columns)))
        var seatIndex = 0

        for _ in 0..<rows {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.distribution = .fillEqually
            rowStack.spacing = 8

            for _ in 0..<columns {
                if seatIndex < ability.seatCount {
                    let cell = SeatCell()
                    cell.configure(seat: collection.seats[seatIndex], ability: ability)
                    cell.onTap = { [weak self] seat in
                        self?.onSeatTapped?(seat)
                    }
                    cell.onLongPress = { [weak self] seat in
                        self?.onSeatLongPressed?(seat)
                    }
                    rowStack.addArrangedSubview(cell)
                    cells.append(cell)
                    seatIndex += 1
                } else {
                    // 补空位,保持网格对齐
                    rowStack.addArrangedSubview(UIView())
                }
            }

            containerStack.addArrangedSubview(rowStack)
        }
    }

    // MARK: - 更新

    func apply(seats: [SeatModel]) {
        collection = SeatCollection(seats: seats, seatCount: ability.seatCount)
        rebuild()
    }

    /// 音量更新。
    ///
    /// **只更新对应格子,不重建整个网格** —— TRTC 的 `onUserVoiceVolume`
    /// 每秒回调一次,重建会导致头像闪烁(Android 端 `Wheat9*Adapter`
    /// 是靠 `notifyItemChanged` 规避的,这里用更直接的方式)。
    func updateVolume(userId: String, volume: Int) {
        collection.updateVolume(userId: userId, volume: volume)
        for cell in cells where cell.userId == userId {
            cell.applyVolume(volume)
        }
    }

    func updateAbility(_ ability: RoomAbility) {
        guard ability != self.ability else { return }
        self.ability = ability
        rebuild()
    }

    /// 更新上麦申请状态。
    ///
    /// 只改空麦的占位文案,不重建网格 ——
    /// 申请状态变化很频繁(点一次就变),重建会让已有头像闪一下。
    func refreshApplyState(_ state: SeatApplyState) {
        applyState = state
        let placeholder = (state == .applying) ? "审批中" : "+"
        for cell in cells where cell.userId == nil {
            cell.setPlaceholder(placeholder)
        }
    }
}

// MARK: - 麦位格子

private final class SeatCell: UIView {

    private let avatarView = UIImageView()
    private let ringLayer = CAShapeLayer()
    private let placeholderLabel = UILabel()
    private let nameLabel = UILabel()
    private let hostBadge = UILabel()
    private let auctionBadge = UILabel()
    private let ktvBadge = UILabel()
    private let micBadge = UILabel()

    private(set) var userId: String?
    private var seat: SeatModel?

    var onTap: ((SeatModel) -> Void)?
    var onLongPress: ((SeatModel) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(longPressed(_:)))
        longPress.minimumPressDuration = 0.45
        addGestureRecognizer(longPress)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        // 光圈画在 self.layer 上,而不是 avatarView.layer 上,
        // 因为 avatarView 开了 clipsToBounds(圆形裁切),画在它里面会被裁掉。
        ringLayer.fillColor = UIColor.clear.cgColor
        ringLayer.strokeColor = Theme.Color.brand.cgColor
        ringLayer.lineWidth = 2
        ringLayer.opacity = 0
        layer.addSublayer(ringLayer)

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 26
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(avatarView)

        placeholderLabel.text = "+"
        placeholderLabel.font = UIFont.systemFont(ofSize: 22, weight: .light)
        placeholderLabel.textColor = Theme.Color.textTertiary
        placeholderLabel.textAlignment = .center
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(placeholderLabel)

        nameLabel.font = UIFont.systemFont(ofSize: 10, weight: .regular)
        nameLabel.textColor = Theme.Color.textSecondary
        nameLabel.textAlignment = .center
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(nameLabel)

        hostBadge.makeBadge(text: "主持", color: Theme.Color.gold)
        auctionBadge.makeBadge(text: "拍卖", color: Theme.Color.live)
        ktvBadge.makeBadge(text: "演唱", color: Theme.Color.success)
        micBadge.makeBadge(text: "闭麦", color: Theme.Color.textTertiary)
        addSubview(hostBadge)
        addSubview(auctionBadge)
        addSubview(ktvBadge)
        addSubview(micBadge)

        NSLayoutConstraint.activate([
            avatarView.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            avatarView.centerXAnchor.constraint(equalTo: centerXAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 52),
            avatarView.heightAnchor.constraint(equalToConstant: 52),

            placeholderLabel.centerXAnchor.constraint(equalTo: avatarView.centerXAnchor),
            placeholderLabel.centerYAnchor.constraint(equalTo: avatarView.centerYAnchor),

            nameLabel.topAnchor.constraint(equalTo: avatarView.bottomAnchor, constant: 4),
            nameLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            nameLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),

            hostBadge.leadingAnchor.constraint(equalTo: avatarView.leadingAnchor, constant: -4),
            hostBadge.topAnchor.constraint(equalTo: avatarView.topAnchor, constant: -4),

            auctionBadge.trailingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 4),
            auctionBadge.bottomAnchor.constraint(equalTo: avatarView.bottomAnchor, constant: 4),

            ktvBadge.centerXAnchor.constraint(equalTo: avatarView.centerXAnchor),
            ktvBadge.bottomAnchor.constraint(equalTo: avatarView.bottomAnchor, constant: 6),

            micBadge.trailingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 6),
            micBadge.topAnchor.constraint(equalTo: avatarView.topAnchor, constant: -4)
        ])
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        avatarView.layer.cornerRadius = avatarView.bounds.width / 2
        ringLayer.frame = avatarView.frame.insetBy(dx: -4, dy: -4)
        ringLayer.path = UIBezierPath(
            ovalIn: CGRect(origin: CGPoint(x: 4, y: 4),
                           size: CGSize(width: avatarView.bounds.width + 8,
                                        height: avatarView.bounds.height + 8))
        ).cgPath
    }

    func configure(seat: SeatModel, ability: RoomAbility) {
        self.seat = seat
        self.userId = seat.userId

        if let userId = seat.userId {
            placeholderLabel.isHidden = true
            avatarView.setImage(url: seat.avatar.flatMap(URL.init(string:)))
            nameLabel.text = seat.nickname.isEmpty ? "用户\(userId.suffix(4))" : seat.nickname
            avatarView.alpha = 1
        } else {
            placeholderLabel.isHidden = false
            avatarView.image = nil
            avatarView.alpha = 0.35
            nameLabel.text = seat.isHost ? "主持位" : "空缺"
        }

        if seat.isMuted {
            avatarView.alpha = 0.5
        }

        // 能力开关驱动角标,而不是复制多套 Cell
        hostBadge.isHidden = !seat.isHost
        auctionBadge.isHidden = !(ability.hasAuction && !seat.isEmpty)
        ktvBadge.isHidden = !(ability.hasKtv && seat.isHost)

        // 闭麦 / 被静音时给出可见标记。
        // 之前这两个字段解析了却没人用 —— 用户看不出谁闭了麦,
        // 房主也分不清「没说话」和「被静音」。
        let micOff = !seat.isEmpty && (!seat.isMicOn || seat.isMuted)
        micBadge.isHidden = !micOff
    }

    /// 音量 0~100 → 光圈透明度 0~0.9
    func applyVolume(_ volume: Int) {
        let normalized = min(max(CGFloat(volume) / 100.0, 0), 1)
        ringLayer.opacity = Float(normalized * 0.9)
    }

    /// 空麦占位文案。申请中显示「审批中」,避免用户以为没点上。
    func setPlaceholder(_ text: String) {
        placeholderLabel.text = text
        placeholderLabel.font = (text == "+")
            ? UIFont.systemFont(ofSize: 22, weight: .light)
            : UIFont.systemFont(ofSize: 10, weight: .medium)
    }

    @objc private func tapped() {
        guard let seat else { return }
        onTap?(seat)
    }

    @objc private func longPressed(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let seat else { return }
        onLongPress?(seat)
    }
}

// MARK: - 角标

private extension UILabel {

    func makeBadge(text: String, color: UIColor) {
        self.text = text
        font = UIFont.systemFont(ofSize: 8, weight: .bold)
        textColor = .white
        backgroundColor = color
        textAlignment = .center
        layer.cornerRadius = 3
        layer.masksToBounds = true
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 26).isActive = true
        heightAnchor.constraint(equalToConstant: 12).isActive = true
    }
}
