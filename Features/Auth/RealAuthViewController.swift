import UIKit

/// 实名认证(安卓 `RealAuthActivity`)。
///
/// 流程与安卓一致:
/// 1. 填姓名 / 身份证 / 手机号 / 性别,勾选协议
/// 2. `faceRecognition` 提交资料,拿到核身工单(faceId / orderNo / nonce / sign)
/// 3. 拉起腾讯慧眼 SDK 做活体核身
/// 4. `recognitionResult` 回查结果并落库
///
/// **第 3 步目前做不了**:慧眼 SDK(`WbCloudFaceVerifySdk`)是私有 CocoaPods 源,
/// 还需要单独的 licence,当前工程没有引入。所以这里走到第 2 步后
/// 明确告诉用户「需要核身 SDK」,而不是假装认证成功。
/// 等 SDK 到位,只需在 `startFaceVerify` 里补上拉起 SDK、成功回调调 `confirm`。
final class RealAuthViewController: BaseViewController {

    /// 人脸核身 SDK 是否可用。
    ///
    /// 用 `canImport` 而不是运行时判断:SDK 没接时这段代码根本不存在,
    /// 不会让编译失败,也不会悄悄走到一个不存在的实现。
    private var hasFaceSDK: Bool {
        #if canImport(WbCloudFaceVerifySdk)
        return true
        #else
        return false
        #endif
    }

    private let realNameField = UITextField()
    private let cardField = UITextField()
    private let phoneField = UITextField()
    private let sexControl = UISegmentedControl(items: ["男", "女"])
    private let agreeButton = UIButton(type: .custom)
    private let submitButton = UIButton(type: .system)

    private var agreed = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "实名认证"
        setupUI()
    }

    // MARK: - UI

    private func setupUI() {
        let background = Theme.androidBackground()
        background.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(background)

        let card = UIView()
        card.backgroundColor = UIColor(hex: 0x0C2A1D)
        card.layer.cornerRadius = 12
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)

        let nameLabel = makeLabel("真实姓名")
        let cardLabel = makeLabel("身份证号码")
        let phoneLabel = makeLabel("手机号码")
        let sexLabel = makeLabel("性别")

        configure(realNameField, placeholder: "请输入真实姓名")
        configure(cardField, placeholder: "请输入 18 位身份证号码")
        cardField.autocapitalizationType = .allCharacters
        configure(phoneField, placeholder: "请输入手机号码")
        phoneField.keyboardType = .numberPad

        sexControl.selectedSegmentIndex = 0
        sexControl.selectedSegmentTintColor = Theme.Color.androidAccent
        sexControl.setTitleTextAttributes([.foregroundColor: Theme.Color.androidBgTop], for: .selected)
        sexControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .normal)
        sexControl.translatesAutoresizingMaskIntoConstraints = false

        // 显式标 [UIView]:数组里混了 UILabel / UITextField / UISegmentedControl,
        // 不标注时 Swift 推不出元素类型(heterogeneous collection literal)
        let inputViews: [UIView] = [nameLabel, cardLabel, phoneLabel, sexLabel,
                                    realNameField, cardField, phoneField, sexControl]
        for inputView in inputViews {
            card.addSubview(inputView)
        }

        agreeButton.setImage(UIImage(systemName: "circle"), for: .normal)
        agreeButton.tintColor = UIColor(white: 1, alpha: 0.6)
        agreeButton.addTarget(self, action: #selector(toggleAgree), for: .touchUpInside)
        agreeButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(agreeButton)

        let agreeLabel = UILabel()
        agreeLabel.text = "我已阅读并同意《实名认证服务协议》"
        agreeLabel.font = Theme.Font.footnote
        agreeLabel.textColor = UIColor(white: 1, alpha: 0.75)
        agreeLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(agreeLabel)

        submitButton.setTitle("下一步 · 人脸核身", for: .normal)
        submitButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .bold)
        submitButton.setTitleColor(Theme.Color.androidBgTop, for: .normal)
        submitButton.backgroundColor = Theme.Color.androidAccent
        submitButton.layer.cornerRadius = 22
        submitButton.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)
        submitButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(submitButton)

        NSLayoutConstraint.activate([
            background.topAnchor.constraint(equalTo: view.topAnchor),
            background.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            background.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            background.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            card.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),

            nameLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            nameLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),

            realNameField.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 8),
            realNameField.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            realNameField.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            realNameField.heightAnchor.constraint(equalToConstant: 40),

            cardLabel.topAnchor.constraint(equalTo: realNameField.bottomAnchor, constant: 16),
            cardLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),

            cardField.topAnchor.constraint(equalTo: cardLabel.bottomAnchor, constant: 8),
            cardField.leadingAnchor.constraint(equalTo: realNameField.leadingAnchor),
            cardField.trailingAnchor.constraint(equalTo: realNameField.trailingAnchor),
            cardField.heightAnchor.constraint(equalToConstant: 40),

            phoneLabel.topAnchor.constraint(equalTo: cardField.bottomAnchor, constant: 16),
            phoneLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),

            phoneField.topAnchor.constraint(equalTo: phoneLabel.bottomAnchor, constant: 8),
            phoneField.leadingAnchor.constraint(equalTo: realNameField.leadingAnchor),
            phoneField.trailingAnchor.constraint(equalTo: realNameField.trailingAnchor),
            phoneField.heightAnchor.constraint(equalToConstant: 40),

            sexLabel.topAnchor.constraint(equalTo: phoneField.bottomAnchor, constant: 16),
            sexLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),

            sexControl.topAnchor.constraint(equalTo: sexLabel.bottomAnchor, constant: 8),
            sexControl.leadingAnchor.constraint(equalTo: realNameField.leadingAnchor),
            sexControl.trailingAnchor.constraint(equalTo: realNameField.trailingAnchor),
            sexControl.heightAnchor.constraint(equalToConstant: 34),
            sexControl.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18),

            agreeButton.topAnchor.constraint(equalTo: card.bottomAnchor, constant: 16),
            agreeButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            agreeButton.widthAnchor.constraint(equalToConstant: 22),
            agreeButton.heightAnchor.constraint(equalToConstant: 22),

            agreeLabel.centerYAnchor.constraint(equalTo: agreeButton.centerYAnchor),
            agreeLabel.leadingAnchor.constraint(equalTo: agreeButton.trailingAnchor, constant: 8),
            agreeLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -20),

            submitButton.topAnchor.constraint(equalTo: agreeButton.bottomAnchor, constant: 24),
            submitButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            submitButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            submitButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    private func makeLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = Theme.Font.bodyMedium
        label.textColor = .white
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }

    private func configure(_ field: UITextField, placeholder: String) {
        field.placeholder = placeholder
        field.font = Theme.Font.body
        field.textColor = .white
        field.backgroundColor = UIColor(white: 1, alpha: 0.08)
        field.layer.cornerRadius = 8
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 1))
        field.leftViewMode = .always
        field.autocorrectionType = .no
        field.translatesAutoresizingMaskIntoConstraints = false
    }

    // MARK: - 动作

    @objc private func toggleAgree() {
        agreed.toggle()
        agreeButton.setImage(UIImage(systemName: agreed ? "checkmark.circle.fill" : "circle"), for: .normal)
        agreeButton.tintColor = agreed ? Theme.Color.androidAccent : UIColor(white: 1, alpha: 0.6)
    }

    @objc private func submitTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }

        let realName = (realNameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cardNum = (cardField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let phone = (phoneField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        guard !realName.isEmpty else {
            showToast("请输入真实姓名")
            return
        }
        if let invalid = IDCardValidator.validate(cardNum) {
            showToast(invalid.errorDescription ?? "身份证号码格式错误")
            return
        }
        if let phoneError = IDCardValidator.phoneError(phone) {
            showToast(phoneError)
            return
        }
        guard agreed else {
            showToast("请先阅读并同意协议")
            return
        }

        // 没有核身 SDK 时不要先建单 —— 那会在腾讯侧留下一条永远用不掉的工单。
        guard hasFaceSDK else {
            showToast("人脸核身 SDK 尚未集成,暂时无法完成实名认证")
            return
        }

        let sex = sexControl.selectedSegmentIndex == 1 ? 2 : 1
        submitButton.isEnabled = false
        showLoading("提交中")
        Task {
            do {
                let ticket = try await RealAuthService.startVerification(
                    realName: realName, cardNum: cardNum, sex: sex, phone: phone
                )
                await MainActor.run {
                    hideLoading()
                    submitButton.isEnabled = true
                    startFaceVerify(ticket)
                }
            } catch {
                await MainActor.run {
                    hideLoading()
                    submitButton.isEnabled = true
                    showError(error)
                }
            }
        }
    }

    /// 拉起慧眼 SDK 做活体核身。
    ///
    /// 目前恒走不到这里(上面 `hasFaceSDK` 为 false 就先拦了)——
    /// 留这个方法是为了 SDK 接入时改动集中在一处。
    private func startFaceVerify(_ ticket: FaceTicket) {
        Log.warn("人脸核身 SDK 未集成,工单 \(ticket.orderNo) 未完成")
        showToast("人脸核身 SDK 尚未集成")
    }
}
