import UIKit

/// PK 布局。
///
/// 对应 Android `PKVideoLayout`(842 行)与 `NewPKLayout`。
/// Android 那份把「布局切换 + 计分 + 倒计时 + 惩罚阶段 + 礼物飘屏」全塞在一个类里,
/// 这里拆成三层:
/// - `PKScoreboard` —— 纯计算(进度比例、倒计时、领先方),可测
/// - `PKGridView` —— 只渲染,不做业务判断
/// - `RoomViewController` —— 负责接 IM 信令并驱动上面两者
///
/// 依赖 `LiveService.connectOtherRoom` 把对方主播的流拉进来(iOS 与 Android 同 API)。
final class PKGridView: UIView {

    private let leftContainer = UIView()
    private let rightContainer = UIView()
    private let leftAvatar = UIImageView()
    private let rightAvatar = UIImageView()
    private let leftName = UILabel()
    private let rightName = UILabel()
    private let leftScore = UILabel()
    private let rightScore = UILabel()

    private let centerStack = UIStackView()
    private let vsLabel = UILabel()
    private let countdownLabel = UILabel()
    private let penaltyLabel = UILabel()

    private let progressTrack = UIView()
    private let leftProgress = UIView()
    private var leftProgressWidth: NSLayoutConstraint?

    private var scoreboard: PKScoreboard?
    private var timer: Timer?

    /// 远端主播的视频画面容器。房间控制器把 TRTC 的 view 挂到这里。
    let leftVideoView = UIView()
    let rightVideoView = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        stopTimer()
    }

    // MARK: - 构建

    private func setup() {
        backgroundColor = UIColor(hex: 0x0B0B0F)

        // 左右两块画面
        for (container, videoView) in [(leftContainer, leftVideoView), (rightContainer, rightVideoView)] {
            container.clipsToBounds = true
            container.backgroundColor = UIColor(hex: 0x15151C)
            container.translatesAutoresizingMaskIntoConstraints = false
            addSubview(container)

            videoView.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(videoView)

            NSLayoutConstraint.activate([
                videoView.topAnchor.constraint(equalTo: container.topAnchor),
                videoView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                videoView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                videoView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ])
        }

        leftAvatar.layer.cornerRadius = 20
        leftAvatar.clipsToBounds = true
        leftAvatar.contentMode = .scaleAspectFill
        rightAvatar.layer.cornerRadius = 20
        rightAvatar.clipsToBounds = true
        rightAvatar.contentMode = .scaleAspectFill
        for (avatar, container) in [(leftAvatar, leftContainer), (rightAvatar, rightContainer)] {
            avatar.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(avatar)
            NSLayoutConstraint.activate([
                avatar.widthAnchor.constraint(equalToConstant: 40),
                avatar.heightAnchor.constraint(equalToConstant: 40),
                avatar.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 8),
                avatar.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -8)
            ])
        }

        for (label, container) in [(leftName, leftContainer), (rightName, rightContainer)] {
            label.font = Theme.Font.caption
            label.textColor = .white
            label.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(label)
        }

        leftScore.font = UIFont.monospacedDigitSystemFont(ofSize: 18, weight: .bold)
        leftScore.textColor = Theme.Color.gold
        leftScore.translatesAutoresizingMaskIntoConstraints = false
        leftContainer.addSubview(leftScore)

        rightScore.font = UIFont.monospacedDigitSystemFont(ofSize: 18, weight: .bold)
        rightScore.textColor = Theme.Color.gold
        rightScore.translatesAutoresizingMaskIntoConstraints = false
        rightContainer.addSubview(rightScore)

        // 中间的 VS + 倒计时
        vsLabel.text = "VS"
        vsLabel.font = UIFont.systemFont(ofSize: 15, weight: .black)
        vsLabel.textColor = Theme.Color.brand
        vsLabel.textAlignment = .center

        countdownLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        countdownLabel.textColor = .white
        countdownLabel.textAlignment = .center

        penaltyLabel.font = UIFont.systemFont(ofSize: 9, weight: .medium)
        penaltyLabel.textColor = Theme.Color.live
        penaltyLabel.textAlignment = .center
        penaltyLabel.isHidden = true

        centerStack.axis = .vertical
        centerStack.spacing = 2
        centerStack.alignment = .center
        centerStack.addArrangedSubview(vsLabel)
        centerStack.addArrangedSubview(countdownLabel)
        centerStack.addArrangedSubview(penaltyLabel)
        centerStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(centerStack)

        // 进度条
        progressTrack.backgroundColor = .white.withAlphaComponent(0.15)
        progressTrack.layer.cornerRadius = 2
        progressTrack.clipsToBounds = true
        progressTrack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(progressTrack)

        leftProgress.backgroundColor = Theme.Color.brand
        leftProgress.translatesAutoresizingMaskIntoConstraints = false
        progressTrack.addSubview(leftProgress)

        NSLayoutConstraint.activate([
            leftContainer.topAnchor.constraint(equalTo: topAnchor),
            leftContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
            leftContainer.bottomAnchor.constraint(equalTo: bottomAnchor),
            leftContainer.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 0.5, constant: -1),

            rightContainer.topAnchor.constraint(equalTo: topAnchor),
            rightContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
            rightContainer.bottomAnchor.constraint(equalTo: bottomAnchor),
            rightContainer.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 0.5, constant: -1),

            leftName.leadingAnchor.constraint(equalTo: leftAvatar.trailingAnchor, constant: 6),
            leftName.centerYAnchor.constraint(equalTo: leftAvatar.centerYAnchor),
            leftName.trailingAnchor.constraint(lessThanOrEqualTo: leftContainer.trailingAnchor, constant: -8),

            rightName.leadingAnchor.constraint(equalTo: rightAvatar.trailingAnchor, constant: 6),
            rightName.centerYAnchor.constraint(equalTo: rightAvatar.centerYAnchor),
            rightName.trailingAnchor.constraint(lessThanOrEqualTo: rightContainer.trailingAnchor, constant: -8),

            leftScore.topAnchor.constraint(equalTo: leftContainer.topAnchor, constant: 12),
            leftScore.leadingAnchor.constraint(equalTo: leftContainer.leadingAnchor, constant: 8),

            rightScore.topAnchor.constraint(equalTo: rightContainer.topAnchor, constant: 12),
            rightScore.trailingAnchor.constraint(equalTo: rightContainer.trailingAnchor, constant: -8),

            centerStack.centerXAnchor.constraint(equalTo: centerXAnchor),
            centerStack.centerYAnchor.constraint(equalTo: centerYAnchor),

            progressTrack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            progressTrack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            progressTrack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -34),
            progressTrack.heightAnchor.constraint(equalToConstant: 4),

            leftProgress.topAnchor.constraint(equalTo: progressTrack.topAnchor),
            leftProgress.leadingAnchor.constraint(equalTo: progressTrack.leadingAnchor),
            leftProgress.bottomAnchor.constraint(equalTo: progressTrack.bottomAnchor)
        ])

        leftProgressWidth = leftProgress.widthAnchor.constraint(
            equalTo: progressTrack.widthAnchor,
            multiplier: 0.5
        )
        leftProgressWidth?.isActive = true
    }

    // MARK: - 渲染

    func render(_ scoreboard: PKScoreboard) {
        self.scoreboard = scoreboard

        leftName.text = scoreboard.left.nickname
        rightName.text = scoreboard.right.nickname
        leftScore.text = Self.format(scoreboard.left.score)
        rightScore.text = Self.format(scoreboard.right.score)

        leftAvatar.setImage(url: scoreboard.left.avatar.flatMap(URL.init(string:)))
        rightAvatar.setImage(url: scoreboard.right.avatar.flatMap(URL.init(string:)))

        penaltyLabel.isHidden = !scoreboard.isPenaltyPhase
        penaltyLabel.text = scoreboard.penaltyReason.map { "惩罚:\($0)" }
        countdownLabel.text = scoreboard.isActive ? scoreboard.countdownText : "已结束"

        // 进度条用 multiplier 无法动态改,直接改宽度约束更直接
        leftProgressWidth?.isActive = false
        leftProgressWidth = leftProgress.widthAnchor.constraint(
            equalTo: progressTrack.widthAnchor,
            multiplier: CGFloat(max(0.02, min(0.98, scoreboard.leftRatio)))
        )
        leftProgressWidth?.isActive = true
        layoutIfNeeded()

        // 倒计时是唯一需要定时刷新的东西,其余都由信令驱动
        if scoreboard.isActive {
            startTimer()
        } else {
            stopTimer()
        }
    }

    func updateScores(left: Double?, right: Double?) {
        guard var scoreboard else { return }
        scoreboard.applyScores(left: left, right: right)
        render(scoreboard)
    }

    // MARK: - 倒计时

    private func startTimer() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, let scoreboard = self.scoreboard else { return }
            if scoreboard.isActive {
                self.countdownLabel.text = scoreboard.countdownText
            } else {
                self.countdownLabel.text = "已结束"
                self.stopTimer()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private static func format(_ value: Double) -> String {
        if value >= 10000 {
            return String(format: "%.1fw", value / 10000)
        }
        return String(format: "%.0f", value)
    }
}
