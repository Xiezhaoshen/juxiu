import UIKit

/// 隐私设置(对应 Android `PrivacySettingActivity`)。
///
/// ## 与 Android 的接口差异
///
/// Android 页面用了 `user/individualCenter/improveGet` 与 `improveSet`,
/// 但现有后端**没有这两个接口**;后端实际提供的是
/// `user/userPower/userPower` + `user/userPower/editPower`,
/// 字段为 `isSite / isShieldEffects / isShieldGiftEffects /
/// isShieldEnterEffects / isShieldWholeStation / isCloseChat / isShowCloseChat`。
///
/// 这里按后端真实字段实现能映射的部分:
/// - 私聊开关 → `isCloseChat`(是否展示由 `isShowCloseChat` 控制)
/// - 隐藏位置 → `isSite`(反向展示,开启即不展示地址)
/// - 屏蔽所有/礼物/入场/全站横幅特效 → 对应的 `isShield*`
///
/// 后端没有 `isBarrage`(弹幕)与守护榜相关字段,页面底部明确标注暂不支持。
final class PrivacySettingsViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let emptyLabel = UILabel()
    private let footerLabel = UILabel()

    private var rows: [PrivacySwitchRow] = []
    private var privateChatRow: PrivacySwitchRow?
    private var isLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "隐私设置"
        setupUI()
        buildRows()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        Task { await load() }
    }

    // MARK: - 构建

    private func setupUI() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 10
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.text = "正在加载…"
        emptyLabel.isHidden = false
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])

        // 加载完成前不展示开关,避免用户看到一份全为关闭的假状态
        scrollView.isHidden = true
    }

    private func buildRows() {
        privateChatRow = makeRow(
            field: .closeChat,
            title: "私聊开关",
            subtitle: "开启后别人不能私信我"
        )
        privateChatRow?.isHidden = true

        _ = makeRow(
            field: .site,
            title: "隐藏位置",
            subtitle: "开启后不展示地址",
            inverted: true
        )

        _ = makeRow(
            field: .shieldAllEffects,
            title: "屏蔽所有特效",
            subtitle: "开启后屏蔽礼物、入场与全站横幅特效"
        )
        _ = makeRow(
            field: .shieldGiftEffects,
            title: "屏蔽礼物特效",
            subtitle: "开启后不播放礼物赠送特效"
        )
        _ = makeRow(
            field: .shieldEnterEffects,
            title: "屏蔽入场特效",
            subtitle: "开启后不播放进场的特效"
        )
        _ = makeRow(
            field: .shieldWholeStation,
            title: "屏蔽全站横幅",
            subtitle: "开启后不播放横幅"
        )

        footerLabel.text = "“弹幕”和“隐藏守护榜”当前服务端未提供对应接口，暂不支持设置。"
        footerLabel.font = Theme.Font.caption
        footerLabel.textColor = Theme.Color.textTertiary
        footerLabel.numberOfLines = 0
        if let lastRow = rows.last {
            contentStack.setCustomSpacing(18, after: lastRow)
        }
        contentStack.addArrangedSubview(footerLabel)
    }

    private func makeRow(field: PrivacyPower.Field,
                         title: String,
                         subtitle: String,
                         inverted: Bool = false) -> PrivacySwitchRow {
        let row = PrivacySwitchRow(
            field: field,
            title: title,
            subtitle: subtitle,
            inverted: inverted
        ) { [weak self] isOn in
            self?.handleToggle(field: field, uiValue: isOn)
        }
        rows.append(row)
        contentStack.addArrangedSubview(row)
        return row
    }

    // MARK: - 数据

    private func load() async {
        guard !isLoading else { return }

        guard AuthManager.shared.isLoggedIn else {
            await MainActor.run {
                scrollView.isHidden = true
                emptyLabel.text = "登录后可设置隐私"
                emptyLabel.isHidden = false
            }
            return
        }

        isLoading = true
        await MainActor.run {
            scrollView.isHidden = true
            emptyLabel.text = "正在加载…"
            emptyLabel.isHidden = false
        }
        do {
            let power = try await SupportService.fetchPrivacyPower()
            await MainActor.run {
                isLoading = false
                scrollView.isHidden = false
                emptyLabel.isHidden = true
                apply(power)
            }
        } catch {
            await MainActor.run {
                isLoading = false
                scrollView.isHidden = true
                emptyLabel.text = "隐私设置加载失败，请稍后重试"
                emptyLabel.isHidden = false
                showError(error)
            }
        }
    }

    private func apply(_ power: PrivacyPower) {
        privateChatRow?.isHidden = !power.showsPrivateChatSwitch

        row(for: .closeChat)?.setOn(power.closeChat, animated: false)
        // 后端 isSite=1 表示展示位置;页面以「隐藏位置」的反向开关展示
        row(for: .site)?.setOn(!power.siteVisible, animated: false)
        row(for: .shieldAllEffects)?.setOn(power.shieldsAllEffects, animated: false)
        row(for: .shieldGiftEffects)?.setOn(power.shieldsGiftEffects, animated: false)
        row(for: .shieldEnterEffects)?.setOn(power.shieldsEnterEffects, animated: false)
        row(for: .shieldWholeStation)?.setOn(power.shieldsWholeStation, animated: false)
    }

    private func row(for field: PrivacyPower.Field) -> PrivacySwitchRow? {
        rows.first { $0.field == field }
    }

    private func handleToggle(field: PrivacyPower.Field, uiValue: Bool) {
        guard let target = row(for: field) else { return }
        let desired = target.inverted ? !uiValue : uiValue
        target.setEnabled(false)

        Task {
            do {
                try await SupportService.updatePrivacyPower([field: desired])
                await MainActor.run {
                    target.setEnabled(true)
                    showToast("设置成功")
                }
            } catch {
                await MainActor.run {
                    target.setEnabled(true)
                    target.setOn(!uiValue, animated: true)
                    showError(error)
                }
            }
        }
    }
}

// MARK: - 开关行

private final class PrivacySwitchRow: UIView {

    let field: PrivacyPower.Field
    let inverted: Bool

    private let toggle = UISwitch()
    private let onToggle: (Bool) -> Void

    init(field: PrivacyPower.Field,
         title: String,
         subtitle: String,
         inverted: Bool,
         onToggle: @escaping (Bool) -> Void) {
        self.field = field
        self.inverted = inverted
        self.onToggle = onToggle
        super.init(frame: .zero)

        backgroundColor = Theme.Color.surface
        layer.cornerRadius = Theme.Metric.cornerMedium

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = Theme.Font.bodyMedium
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        let subtitleLabel = UILabel()
        subtitleLabel.text = subtitle
        subtitleLabel.font = Theme.Font.caption
        subtitleLabel.textColor = Theme.Color.textTertiary
        subtitleLabel.numberOfLines = 0
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(subtitleLabel)

        toggle.onTintColor = Theme.Color.brand
        toggle.addTarget(self, action: #selector(toggleChanged), for: .valueChanged)
        toggle.translatesAutoresizingMaskIntoConstraints = false
        addSubview(toggle)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: toggle.leadingAnchor, constant: -12),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: toggle.leadingAnchor, constant: -12),
            subtitleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),

            toggle.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            toggle.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setOn(_ value: Bool, animated: Bool) {
        toggle.setOn(value, animated: animated)
    }

    func setEnabled(_ enabled: Bool) {
        toggle.isEnabled = enabled
    }

    @objc private func toggleChanged() {
        onToggle(toggle.isOn)
    }
}
