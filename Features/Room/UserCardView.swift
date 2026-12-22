import UIKit

/// 用户卡片。
///
/// 对应 Android `RoomUserCardPop` / `ChatUserDetailsActivity`。
/// 数据来源:`user/userExtend/otherUserCenter`(Android `URL_INDIVIDUALCENTER_PERSONALCENTER`),
/// 参数 `toUserId`。
///
/// 做成「先展示已知信息,再异步补全」:
/// 从麦位或观众列表点进来时,昵称和头像已经有了,不该让用户对着空白卡片等网络。
/// Android 那边是先弹空卡片再填,视觉上会闪一下。
final class UserCardView: UIView {

    private let dimView = UIView()
    private let card = UIView()
    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let idLabel = UILabel()
    private let badgeStack = UIStackView()
    private let closeButton = UIButton(type: .system)
    private let actionStack = UIStackView()

    private let userId: String
    private var profile: JSONObject?
    private var isFollowing = false
    private weak var followButton: UIButton?

    /// 点击某个操作(关注 / 私信 / 送礼)
    var onAction: ((_ action: String) -> Void)?
    /// 关注状态变化时回调,便于房间里同步刷新
    var onFollowChanged: ((Bool) -> Void)?

    init(userId: String, nickname: String?, avatar: String?) {
        self.userId = userId
        super.init(frame: .zero)
        setup()
        // 先用已知信息填充,网络回来再覆盖
        nameLabel.text = nickname ?? "用户"
        avatarView.setImage(url: avatar.flatMap(URL.init(string:)))
        loadProfile()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 构建

    private func setup() {
        backgroundColor = .clear

        dimView.backgroundColor = Theme.Color.scrim(0.5)
        dimView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dimView)
        dimView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(dismiss)))

        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerLarge
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 36
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(avatarView)

        nameLabel.font = Theme.Font.headline
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.textAlignment = .center
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(nameLabel)

        idLabel.font = Theme.Font.caption
        idLabel.textColor = Theme.Color.textTertiary
        idLabel.textAlignment = .center
        idLabel.text = "ID: \(userId)"
        idLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(idLabel)

        badgeStack.axis = .horizontal
        badgeStack.spacing = 6
        badgeStack.alignment = .center
        badgeStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(badgeStack)

        closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        closeButton.tintColor = Theme.Color.textSecondary
        closeButton.addTarget(self, action: #selector(dismiss), for: .touchUpInside)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(closeButton)

        actionStack.axis = .horizontal
        actionStack.spacing = 10
        actionStack.distribution = .fillEqually
        actionStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(actionStack)

        for (index, title) in ["关注", "私信", "主页", "送礼"].enumerated() {
            let button = UIButton(type: .system)
            button.setTitle(title, for: .normal)
            button.titleLabel?.font = Theme.Font.bodyMedium
            button.setTitleColor(index == 3 ? .white : Theme.Color.textPrimary, for: .normal)
            button.backgroundColor = index == 3 ? Theme.Color.brand : Theme.Color.surfaceElevated
            button.layer.cornerRadius = 18
            button.tag = index
            button.addTarget(self, action: #selector(actionTapped(_:)), for: .touchUpInside)
            button.heightAnchor.constraint(equalToConstant: 36).isActive = true
            actionStack.addArrangedSubview(button)

            if index == 0 {
                followButton = button
            }
        }

        NSLayoutConstraint.activate([
            dimView.topAnchor.constraint(equalTo: topAnchor),
            dimView.leadingAnchor.constraint(equalTo: leadingAnchor),
            dimView.trailingAnchor.constraint(equalTo: trailingAnchor),
            dimView.bottomAnchor.constraint(equalTo: bottomAnchor),

            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 280),

            avatarView.topAnchor.constraint(equalTo: card.topAnchor, constant: 24),
            avatarView.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 72),
            avatarView.heightAnchor.constraint(equalToConstant: 72),

            closeButton.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),
            closeButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),

            nameLabel.topAnchor.constraint(equalTo: avatarView.bottomAnchor, constant: 12),
            nameLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            nameLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),

            idLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            idLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            idLabel.trailingAnchor.constraint(equalTo: nameLabel.trailingAnchor),

            badgeStack.topAnchor.constraint(equalTo: idLabel.bottomAnchor, constant: 10),
            badgeStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),

            actionStack.topAnchor.constraint(equalTo: badgeStack.bottomAnchor, constant: 18),
            actionStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            actionStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            actionStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -20)
        ])

        card.alpha = 0
        card.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
    }

    // MARK: - 展示

    func present(in host: UIView) {
        frame = host.bounds
        host.addSubview(self)

        UIView.animate(withDuration: 0.2) {
            self.card.alpha = 1
            self.card.transform = .identity
        }
    }

    @objc func dismiss() {
        UIView.animate(withDuration: 0.15, animations: {
            self.card.alpha = 0
            self.card.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
        }, completion: { _ in
            self.removeFromSuperview()
        })
    }

    @objc private func actionTapped(_ sender: UIButton) {
        switch sender.tag {
        case 0:
            toggleFollow()
        case 1:
            closeAndForward("message")
        case 2:
            closeAndForward("profile")
        case 3:
            closeAndForward("gift")
        default:
            break
        }
    }

    private func closeAndForward(_ action: String) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.onAction?(action)
        }
    }

    /// 关注 / 取关。
    ///
    /// 采用**乐观更新**:点下去立刻变「已关注」,失败再回滚。
    /// 关注是个高频轻动作,等一次网络往返的体感很差;
    /// 而回滚的代价很小(按钮变回去),所以这个取舍是划算的。
    private func toggleFollow() {
        guard !userId.isEmpty else { return }

        let target = !isFollowing
        setFollowing(target, animated: true)

        Task {
            do {
                let result = try await SocialService.toggleFollow(
                    userId: userId,
                    currentlyFollowing: !target
                )
                await MainActor.run {
                    self.setFollowing(result, animated: false)
                    self.onFollowChanged?(result)
                }
            } catch {
                await MainActor.run {
                    self.setFollowing(!target, animated: true)
                    Log.warn("关注操作失败:\((error as? LocalizedError)?.errorDescription ?? "")")
                }
            }
        }
    }

    private func setFollowing(_ value: Bool, animated: Bool) {
        isFollowing = value

        let title = value ? "已关注" : "关注"
        let background = value ? Theme.Color.surfaceElevated : Theme.Color.brand
        let titleColor = value ? Theme.Color.textSecondary : UIColor.white

        let apply = {
            self.followButton?.setTitle(title, for: .normal)
            self.followButton?.backgroundColor = background
            self.followButton?.setTitleColor(titleColor, for: .normal)
        }

        if animated {
            UIView.transition(with: followButton ?? self, duration: 0.15,
                              options: .transitionCrossDissolve, animations: apply)
        } else {
            apply()
        }
    }

    // MARK: - 数据

    private func loadProfile() {
        Task {
            do {
                let raw = try await APIClient.shared.request(
                    Endpoint(
                        path: "user/userExtend/otherUserCenter", method: .get,
                        parameters: Endpoint.params(("toUserId", userId))
                    ),
                    as: JSONObject.self
                )
                await MainActor.run { apply(raw) }
            } catch {
                Log.warn("用户资料加载失败:\((error as? LocalizedError)?.errorDescription ?? "")")
            }
        }
    }

    private func apply(_ raw: JSONObject) {
        profile = raw

        // 后端可能把用户对象包一层
        let user = raw.object("userVO", "user", "userInfo") ?? raw

        if let nickname = user.string("nickname", "nickName") {
            nameLabel.text = nickname
        }
        avatarView.setImage(url: user.string("image", "userImage", "avatar").flatMap(URL.init(string:)))

        badgeStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        if let sex = user.int("sex") {
            addBadge(sex == 2 ? "女" : "男", color: sex == 2 ? Theme.Color.live : Theme.Color.brand)
        }
        if let age = user.int("age") {
            addBadge("\(age)岁", color: Theme.Color.surfaceElevated)
        }
        if let showId = user.string("showId") {
            addBadge("ID \(showId)", color: Theme.Color.surfaceElevated)
        }
        if user.int("peerageId").map({ $0 > 0 }) == true {
            addBadge("爵位", color: Theme.Color.gold)
        }

        // 关注状态:后端字段名待实测,多候选兜底
        if let following = user.bool("isAttention", "isFollow", "attention", "followed") {
            setFollowing(following, animated: false)
        }
    }

    private func addBadge(_ text: String, color: UIColor) {
        let label = UILabel()
        label.text = text
        label.font = UIFont.systemFont(ofSize: 10, weight: .medium)
        label.textColor = .white
        label.backgroundColor = color
        label.textAlignment = .center
        label.layer.cornerRadius = 8
        label.layer.masksToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        label.heightAnchor.constraint(equalToConstant: 16).isActive = true
        label.widthAnchor.constraint(greaterThanOrEqualToConstant: 28).isActive = true
        badgeStack.addArrangedSubview(label)
    }
}
