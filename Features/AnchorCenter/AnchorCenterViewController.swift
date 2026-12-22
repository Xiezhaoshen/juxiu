import UIKit

/// 主播中心。对应安卓 `AnchorCenterActivity`:
/// 汇总「我的房间 / 开播记录 / 我的推广」三个主播入口。
/// 安卓在「我的」入口处先校验已加入公会;这里若未入会给出提示,仍允许查看已有入口。
final class AnchorCenterViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let avatarView = UIImageView()
    private let nameLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "主播中心"
        setupUI()
        renderUser()
    }

    private func setupUI() {
        let background = Theme.androidBackground()
        background.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(background)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            background.topAnchor.constraint(equalTo: view.topAnchor),
            background.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            background.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            background.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16)
        ])

        contentStack.addArrangedSubview(makeHeaderCard())

        contentStack.addArrangedSubview(makeEntry(title: "我的房间",
                                                  subtitle: "查看/管理自己创建的房间",
                                                  action: #selector(roomsTapped)))
        contentStack.addArrangedSubview(makeEntry(title: "开播记录",
                                                  subtitle: "按天查看直播时长与收益",
                                                  action: #selector(recordsTapped)))
        contentStack.addArrangedSubview(makeEntry(title: "我的推广",
                                                  subtitle: "推广中心 / 邀请记录 / 推广规则",
                                                  action: #selector(promoteTapped)))
    }

    private func renderUser() {
        let user = AuthManager.shared.currentUser
        nameLabel.text = user?.displayName ?? "主播"
        avatarView.setImage(url: user?.image.flatMap(URL.init(string:)))
    }

    private func makeHeaderCard() -> UIView {
        let card = UIView()
        card.backgroundColor = UIColor(hex: 0x0C2A1D)
        card.layer.cornerRadius = 12

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 28
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(avatarView)

        nameLabel.font = Theme.Font.title
        nameLabel.textColor = .white
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(nameLabel)

        NSLayoutConstraint.activate([
            avatarView.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            avatarView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            avatarView.widthAnchor.constraint(equalToConstant: 56),
            avatarView.heightAnchor.constraint(equalToConstant: 56),
            avatarView.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18),

            nameLabel.centerYAnchor.constraint(equalTo: avatarView.centerYAnchor),
            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: card.trailingAnchor, constant: -16)
        ])
        return card
    }

    private func makeEntry(title: String, subtitle: String, action: Selector) -> UIButton {
        let button = UIButton(type: .custom)
        button.backgroundColor = UIColor(hex: 0x0C2A1D)
        button.layer.cornerRadius = 12
        button.heightAnchor.constraint(equalToConstant: 64).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = .white
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(titleLabel)

        let subtitleLabel = UILabel()
        subtitleLabel.text = subtitle
        subtitleLabel.font = Theme.Font.caption
        subtitleLabel.textColor = UIColor(white: 1, alpha: 0.55)
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(subtitleLabel)

        let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
        chevron.tintColor = UIColor(white: 1, alpha: 0.35)
        chevron.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(chevron)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: button.topAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 16),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -8),

            chevron.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -16),
            chevron.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 10),
            chevron.heightAnchor.constraint(equalToConstant: 16)
        ])
        return button
    }

    @objc private func roomsTapped() {
        navigationController?.pushViewController(MyRoomsViewController(), animated: true)
    }

    @objc private func recordsTapped() {
        navigationController?.pushViewController(BroadcastRecordsViewController(), animated: true)
    }

    @objc private func promoteTapped() {
        navigationController?.pushViewController(InviteCenterViewController(), animated: true)
    }
}
