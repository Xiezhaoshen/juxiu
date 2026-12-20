import UIKit

/// 麦位管理面板。
///
/// 长按麦位弹出,可选项由 `RoomPermissions.seatActions` 决定 ——
/// 换句话说,**什么角色看到什么按钮由权限矩阵算出来**,不是在这里 if-else 判断。
///
/// 这样做的原因:Android 端 `Room9View`、`ManagerRoomActivity`、`Wheat9Adapter`
/// 各自判断一次身份,三处口径不一致几乎必然出现
/// (曾经出现「管理能踢房主」的路径)。
final class SeatManageSheet: UIView {

    private let dimView = UIView()
    private let panel = UIView()
    private let titleLabel = UILabel()
    private let actionStack = UIStackView()
    private let cancelButton = UIButton(type: .system)

    private let seat: SeatModel
    private let actions: [SeatAction]

    var onSelect: ((SeatAction) -> Void)?

    init(seat: SeatModel, actions: [SeatAction]) {
        self.seat = seat
        self.actions = actions
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = .clear

        dimView.backgroundColor = Theme.Color.scrim(0.35)
        dimView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dimView)
        dimView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(dismiss)))

        panel.backgroundColor = Theme.Color.surface
        panel.layer.cornerRadius = 16
        panel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        panel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(panel)

        let who = seat.nickname.isEmpty ? "\(seat.index) 号麦" : seat.nickname
        titleLabel.text = who
        titleLabel.font = Theme.Font.title
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(titleLabel)

        actionStack.axis = .vertical
        actionStack.spacing = 0
        actionStack.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(actionStack)

        for action in actions {
            let button = UIButton(type: .system)
            button.setTitle(action.title, for: .normal)
            button.titleLabel?.font = Theme.Font.body
            button.setTitleColor(action.isDestructive ? Theme.Color.live : Theme.Color.textPrimary,
                                 for: .normal)
            button.heightAnchor.constraint(equalToConstant: 50).isActive = true
            button.tag = actions.firstIndex(of: action) ?? 0
            button.addTarget(self, action: #selector(actionTapped(_:)), for: .touchUpInside)
            actionStack.addArrangedSubview(button)

            let line = UIView()
            line.backgroundColor = Theme.Color.separator
            line.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
            actionStack.addArrangedSubview(line)
        }

        cancelButton.setTitle("取消", for: .normal)
        cancelButton.titleLabel?.font = Theme.Font.bodyMedium
        cancelButton.setTitleColor(Theme.Color.textSecondary, for: .normal)
        cancelButton.addTarget(self, action: #selector(dismiss), for: .touchUpInside)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(cancelButton)

        let panelHeight = 72 + CGFloat(actions.count) * 51

        NSLayoutConstraint.activate([
            dimView.topAnchor.constraint(equalTo: topAnchor),
            dimView.leadingAnchor.constraint(equalTo: leadingAnchor),
            dimView.trailingAnchor.constraint(equalTo: trailingAnchor),
            dimView.bottomAnchor.constraint(equalTo: bottomAnchor),

            panel.leadingAnchor.constraint(equalTo: leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor),
            panel.heightAnchor.constraint(equalToConstant: panelHeight),

            titleLabel.topAnchor.constraint(equalTo: panel.topAnchor, constant: 16),
            titleLabel.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            titleLabel.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),

            actionStack.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            actionStack.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            actionStack.trailingAnchor.constraint(equalTo: panel.trailingAnchor),

            cancelButton.topAnchor.constraint(equalTo: actionStack.bottomAnchor, constant: 8),
            cancelButton.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            cancelButton.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            cancelButton.bottomAnchor.constraint(equalTo: panel.safeAreaLayoutGuide.bottomAnchor, constant: -8)
        ])
    }

    func present(in host: UIView) {
        frame = host.bounds
        host.addSubview(self)

        let height = 72 + CGFloat(actions.count) * 51
        panel.transform = CGAffineTransform(translationX: 0, y: height)
        UIView.animate(withDuration: 0.22) {
            self.panel.transform = .identity
        }
    }

    @objc func dismiss() {
        let height = 72 + CGFloat(actions.count) * 51
        UIView.animate(withDuration: 0.18, animations: {
            self.panel.transform = CGAffineTransform(translationX: 0, y: height)
        }, completion: { _ in
            self.removeFromSuperview()
        })
    }

    @objc private func actionTapped(_ sender: UIButton) {
        guard sender.tag >= 0, sender.tag < actions.count else { return }
        let action = actions[sender.tag]
        dismiss()
        // 等收起动画结束时再回调,避免面板还没走就弹了 toast
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.onSelect?(action)
        }
    }
}
