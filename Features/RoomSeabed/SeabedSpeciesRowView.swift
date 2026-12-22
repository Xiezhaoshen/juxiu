import UIKit

/// 海洋生物行：图片 / 名称 / 倍数 / 本轮已下注 / 本次输入 / +/-。
final class SeabedSpeciesRowView: UIView {

    var onAdd: (() -> Void)?
    var onSubtract: (() -> Void)?

    private let iconView = UIImageView()
    private let nameLabel = UILabel()
    private let multipleLabel = UILabel()
    private let currentBetLabel = UILabel()
    private let pendingLabel = UILabel()
    private let subtractButton = UIButton(type: .system)
    private let addButton = UIButton(type: .system)

    private var controlsEnabled = false
    private var pendingDewNum = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = Theme.Color.surface
        layer.cornerRadius = 14
        clipsToBounds = true
        translatesAutoresizingMaskIntoConstraints = false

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

        multipleLabel.font = Theme.Font.caption
        multipleLabel.textColor = Theme.Color.gold
        multipleLabel.setContentHuggingPriority(.required, for: .horizontal)
        multipleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        currentBetLabel.font = Theme.Font.caption
        currentBetLabel.textColor = Theme.Color.textSecondary

        pendingLabel.font = Theme.Font.caption
        pendingLabel.textColor = Theme.Color.textSecondary

        let nameRow = UIStackView(arrangedSubviews: [nameLabel, multipleLabel])
        nameRow.axis = .horizontal
        nameRow.alignment = .center
        nameRow.spacing = 6

        let infoStack = UIStackView(arrangedSubviews: [nameRow, currentBetLabel, pendingLabel])
        infoStack.axis = .vertical
        infoStack.alignment = .leading
        infoStack.spacing = 2

        subtractButton.setImage(UIImage(systemName: "minus.circle.fill"), for: .normal)
        addButton.setImage(UIImage(systemName: "plus.circle.fill"), for: .normal)
        subtractButton.tintColor = Theme.Color.brand
        addButton.tintColor = Theme.Color.brand
        subtractButton.addTarget(self, action: #selector(subtractTapped), for: .touchUpInside)
        addButton.addTarget(self, action: #selector(addTapped), for: .touchUpInside)

        let buttonStack = UIStackView(arrangedSubviews: [subtractButton, addButton])
        buttonStack.axis = .horizontal
        buttonStack.alignment = .center
        buttonStack.spacing = 4

        let mainStack = UIStackView(arrangedSubviews: [iconView, infoStack, buttonStack])
        mainStack.axis = .horizontal
        mainStack.alignment = .center
        mainStack.spacing = 10
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(mainStack)

        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 56),
            iconView.heightAnchor.constraint(equalToConstant: 56),
            subtractButton.widthAnchor.constraint(equalToConstant: 34),
            subtractButton.heightAnchor.constraint(equalToConstant: 34),
            addButton.widthAnchor.constraint(equalToConstant: 34),
            addButton.heightAnchor.constraint(equalToConstant: 34),

            mainStack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            mainStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
            mainStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            mainStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12)
        ])
    }

    func configure(species: SeabedSpecies,
                   currentBet: Int,
                   pending: Int,
                   enabled: Bool) {
        nameLabel.text = species.name
        multipleLabel.text = "×\(max(1, species.multiple))"
        currentBetLabel.text = "本轮已下注：\(max(0, currentBet))"
        pendingDewNum = max(0, pending)
        pendingLabel.text = "本次输入：\(pendingDewNum)"
        pendingLabel.textColor = pendingDewNum > 0 ? Theme.Color.gold : Theme.Color.textSecondary
        controlsEnabled = enabled
        iconView.setImage(url: species.imageURL.flatMap(URL.init(string:)),
                          placeholder: UIImage(systemName: "fish"))
        updateButtonStates()
    }

    private func updateButtonStates() {
        addButton.isEnabled = controlsEnabled
        subtractButton.isEnabled = controlsEnabled && pendingDewNum > 0
        alpha = controlsEnabled ? 1 : 0.65
    }

    @objc private func addTapped() {
        onAdd?()
    }

    @objc private func subtractTapped() {
        onSubtract?()
    }
}
