import UIKit

/// 账号安全。
///
/// 安卓 `AccountSafeActivity` 的四个入口:修改登录密码、更换手机号、
/// 修改邮箱、支付密码。现有后端:
/// - 登录密码:`user/changePwd`(旧密码 / 手机验证码两条路径)
/// - 手机号:`user/changeMobile`(已有 `ChangePhoneViewController`)
/// - 支付密码:`user/userAccount/setPassword` / `verPassword`(设置/校验)
/// - 邮箱在 `zb_user` / App 端 Controller 里没有字段和接口,暂不放入口。
final class AccountSafeViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "账号安全"
        setupUI()
    }

    private func setupUI() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor,
                                                  constant: Theme.Metric.horizontalInset),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor,
                                                   constant: -Theme.Metric.horizontalInset)
        ])

        buildPasswordSection()
        buildPayPasswordSection()
        buildPhoneSection()
    }

    private func buildPasswordSection() {
        contentStack.addArrangedSubview(makeSectionTitle("登录密码"))

        let list = MenuListView(items: [
            .init(title: "修改登录密码", value: "旧密码验证"),
            .init(title: "手机验证码修改密码", value: "短信验证")
        ])
        list.onSelect = { [weak self] index in
            switch index {
            case 0:
                self?.navigationController?.pushViewController(ModifyPasswordViewController(), animated: true)
            case 1:
                self?.navigationController?.pushViewController(PhonePasswordChangeViewController(), animated: true)
            default:
                break
            }
        }
        contentStack.addArrangedSubview(list)
    }

    private func buildPayPasswordSection() {
        contentStack.addArrangedSubview(makeSectionTitle("支付密码"))

        let list = MenuListView(items: [
            .init(title: "设置 / 修改支付密码", value: "6 位数字")
        ])
        list.onSelect = { [weak self] _ in
            self?.navigationController?.pushViewController(PayPasswordViewController(), animated: true)
        }
        contentStack.addArrangedSubview(list)
    }

    private func buildPhoneSection() {
        contentStack.addArrangedSubview(makeSectionTitle("手机号"))

        let bound: String? = (AuthManager.shared.currentUser?.mobile?.isEmpty == false) ? "已绑定" : nil
        let list = MenuListView(items: [
            .init(title: "更换手机号", value: bound)
        ])
        list.onSelect = { [weak self] _ in
            self?.navigationController?.pushViewController(ChangePhoneViewController(), animated: true)
        }
        contentStack.addArrangedSubview(list)
    }

    private func makeSectionTitle(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = Theme.Font.footnote
        label.textColor = Theme.Color.textTertiary
        return label
    }
}
