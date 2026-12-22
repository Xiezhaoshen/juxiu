import UIKit

/// 我的情侣(CP)。
///
/// 对应 Android `app/.../mine/activity/MyCoupleActivity`。
///
/// **阻塞(已核对后端源码)**:
/// Android 调用的 `user/userCp/getCpMessage` 与 `user/userCp/girlRelieveCp`
/// 在后端 Controller 中都不存在(全局搜索无匹配),且后端没有 `RestUserCpController`。
/// 按任务要求不伪造接口,这里只保留明确的占位页,不发起任何网络请求。
///
/// 等后端补上 `user/userCp/getCpMessage` / `girlRelieveCp` 后,再按
/// `MyCoupleActivity` 的字段(左右用户、相伴天数、有效期、解除费用)实现。
final class MyCoupleViewController: BaseViewController {

    private let userId: String

    init(userId: String = "") {
        self.userId = userId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "我的情侣"
        setupPlaceholder()
    }

    private func setupPlaceholder() {
        let icon = UIImageView(image: UIImage(systemName: "heart.slash"))
        icon.tintColor = Theme.Color.textTertiary
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = UILabel()
        titleLabel.text = "情侣功能暂未开放"
        titleLabel.font = Theme.Font.headline
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let detailLabel = UILabel()
        detailLabel.text = "后端还没有提供情侣关系查询与解除接口。\n等接口就绪后即可查看情侣信息。"
        detailLabel.font = Theme.Font.footnote
        detailLabel.textColor = Theme.Color.textTertiary
        detailLabel.textAlignment = .center
        detailLabel.numberOfLines = 0
        detailLabel.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView(arrangedSubviews: [icon, titleLabel, detailLabel])
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -32),

            icon.widthAnchor.constraint(equalToConstant: 40),
            icon.heightAnchor.constraint(equalToConstant: 40)
        ])
    }
}
