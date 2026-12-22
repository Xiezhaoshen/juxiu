import UIKit

/// 开奖结果浮层：中奖生物、自己下注的露珠、倍数 × 汇率结果。
///
/// 汇率来自 IM `sync_seabed_rewards` 或 `config(gameSeabed, dewdropToDiamond)`；
/// 两者都拿不到时显示「汇率暂未获取」，不填假数据。
final class SeabedResultViewController: UIViewController {

    private let summary: SeabedRewardSummary

    private let iconView = UIImageView()

    init(summary: SeabedRewardSummary) {
        self.summary = summary
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setup()
    }

    private func setup() {
        view.backgroundColor = UIColor.black.withAlphaComponent(0.6)

        let card = UIView()
        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = 18
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)

        let titleLabel = UILabel()
        titleLabel.text = "探险结果"
        titleLabel.font = Theme.Font.headline
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.textAlignment = .center

        iconView.contentMode = .scaleAspectFit
        iconView.clipsToBounds = true
        iconView.layer.cornerRadius = 12
        iconView.backgroundColor = Theme.Color.surfaceElevated
        iconView.image = UIImage(systemName: "fish")
        iconView.tintColor = Theme.Color.textTertiary
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.setImage(url: summary.winnerImageURL.flatMap(URL.init(string:)),
                          placeholder: UIImage(systemName: "fish"))

        let iconRow = UIStackView(arrangedSubviews: [iconView])
        iconRow.axis = .horizontal
        iconRow.alignment = .center
        iconRow.distribution = .equalCentering

        let winnerLabel = UILabel()
        winnerLabel.text = "本轮开出：\(summary.winnerName)"
        winnerLabel.font = Theme.Font.title
        winnerLabel.textColor = Theme.Color.gold
        winnerLabel.textAlignment = .center
        winnerLabel.numberOfLines = 0

        let betLabel = UILabel()
        if summary.isWinner {
            betLabel.text = "你的下注：\(summary.ownBetDewNum) 露珠"
        } else {
            betLabel.text = "你本轮未押中该海洋生物"
        }
        betLabel.font = Theme.Font.body
        betLabel.textColor = Theme.Color.textSecondary
        betLabel.textAlignment = .center
        betLabel.numberOfLines = 0

        let multipleLabel = UILabel()
        multipleLabel.text = "倍数：×\(max(1, summary.multiple))"
        multipleLabel.font = Theme.Font.footnote
        multipleLabel.textColor = Theme.Color.textSecondary
        multipleLabel.textAlignment = .center

        let rewardLabel = UILabel()
        rewardLabel.font = Theme.Font.footnote
        rewardLabel.textColor = Theme.Color.textSecondary
        rewardLabel.textAlignment = .center
        rewardLabel.numberOfLines = 0

        if summary.isWinner {
            if summary.dewdropToDiamond > 0 {
                let formula = "\(summary.ownBetDewNum) × \(max(1, summary.multiple)) × \(summary.dewdropToDiamond)"
                rewardLabel.text = "奖励：\(formula) = \(summary.winIntegralNum) 星币礼物"
            } else {
                let formula = "\(summary.ownBetDewNum) × \(max(1, summary.multiple)) × 汇率（暂未获取）"
                rewardLabel.text = "奖励：\(formula)，实际以到账为准"
            }
        } else {
            rewardLabel.text = "本轮未获得奖励"
        }

        let closeButton = UIButton(type: .system)
        closeButton.setTitle("知道了", for: .normal)
        closeButton.titleLabel?.font = Theme.Font.bodyMedium
        closeButton.setTitleColor(.white, for: .normal)
        closeButton.backgroundColor = Theme.Color.brand
        closeButton.layer.cornerRadius = Theme.Metric.cornerMedium
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        closeButton.heightAnchor.constraint(equalToConstant: 44).isActive = true

        let stack = UIStackView(arrangedSubviews: [
            titleLabel, iconRow, winnerLabel, betLabel, multipleLabel, rewardLabel, closeButton
        ])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 120),
            iconView.heightAnchor.constraint(equalToConstant: 120),

            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.82),

            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20)
        ])
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }
}
