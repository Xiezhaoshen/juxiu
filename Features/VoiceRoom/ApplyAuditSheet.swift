import UIKit

/// 上麦申请审批面板(房主 / 管理可见)。
///
/// 对应 Android `ApplyWheatAuditPop`。
/// 接口:`direct/directSeeding/userWheatList` 拉列表,`verseSeatAudit` 审批。
///
/// 一个产品上的判断:审批**不做批量**,一次只能处理一个。
/// 因为房主的注意力资源有限,批量通过容易出现「放进来一堆不想放的人」,
/// 而麦位只有 9 个,回滚代价比逐个点高。
final class ApplyAuditSheet: UIView {

    private let dimView = UIView()
    private let panel = UIView()
    private let titleLabel = UILabel()
    private let closeButton = UIButton(type: .system)
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let emptyLabel = UILabel()

    private let roomId: String
    private var applicants: [SeatApplicant] = []

    /// 审批回调:(申请人, 是否同意)
    var onAudit: ((SeatApplicant, Bool) -> Void)?

    init(roomId: String) {
        self.roomId = roomId
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 构建

    private func setup() {
        backgroundColor = .clear

        dimView.backgroundColor = Theme.Color.scrim(0.4)
        dimView.alpha = 0
        dimView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dimView)
        dimView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(dismiss)))

        panel.backgroundColor = Theme.Color.surface
        panel.layer.cornerRadius = 16
        panel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        panel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(panel)

        titleLabel.text = "上麦申请"
        titleLabel.font = Theme.Font.title
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(titleLabel)

        closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        closeButton.tintColor = Theme.Color.textSecondary
        closeButton.addTarget(self, action: #selector(dismiss), for: .touchUpInside)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(closeButton)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 64
        tableView.dataSource = self
        tableView.register(ApplicantCell.self, forCellReuseIdentifier: ApplicantCell.reuseID)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(tableView)

        emptyLabel.text = "暂时没有人申请上麦"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            dimView.topAnchor.constraint(equalTo: topAnchor),
            dimView.leadingAnchor.constraint(equalTo: leadingAnchor),
            dimView.trailingAnchor.constraint(equalTo: trailingAnchor),
            dimView.bottomAnchor.constraint(equalTo: bottomAnchor),

            panel.leadingAnchor.constraint(equalTo: leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor),
            panel.heightAnchor.constraint(equalToConstant: 420),

            titleLabel.topAnchor.constraint(equalTo: panel.topAnchor, constant: 16),
            titleLabel.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),

            closeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            closeButton.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),

            tableView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: panel.safeAreaLayoutGuide.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: panel.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: tableView.centerYAnchor)
        ])
    }

    // MARK: - 展示

    func present(in host: UIView) {
        frame = host.bounds
        host.addSubview(self)

        panel.transform = CGAffineTransform(translationX: 0, y: 420)
        UIView.animate(withDuration: 0.24) {
            self.dimView.alpha = 1
            self.panel.transform = .identity
        }

        load()
    }

    @objc func dismiss() {
        UIView.animate(withDuration: 0.2, animations: {
            self.dimView.alpha = 0
            self.panel.transform = CGAffineTransform(translationX: 0, y: 420)
        }, completion: { _ in
            self.removeFromSuperview()
        })
    }

    // MARK: - 数据

    private func load() {
        Task {
            do {
                let raw = try await SeatService.fetchApplyList(roomId: roomId)
                await MainActor.run {
                    applicants = raw.map(SeatApplicant.init)
                    tableView.reloadData()
                    emptyLabel.isHidden = !applicants.isEmpty
                }
            } catch {
                await MainActor.run {
                    emptyLabel.isHidden = false
                    emptyLabel.text = "加载失败"
                }
            }
        }
    }

    private func audit(_ applicant: SeatApplicant, approved: Bool) {
        // 审批必须带申请记录 ID。拿不到就别发请求,否则后端无法定位这条申请。
        guard !applicant.id.isEmpty else {
            Log.error("上麦申请缺少记录 ID,无法审批 userId=\(applicant.userId)")
            return
        }

        // 先乐观移除,失败再放回来 —— 房主连点审批时不该等网络
        let index = applicants.firstIndex { $0.id == applicant.id }
        applicants.removeAll { $0.id == applicant.id }
        tableView.reloadData()
        emptyLabel.isHidden = !applicants.isEmpty

        Task {
            do {
                // 安卓 1.2.5 的 ApplyWheatPop / InviteWheatPop 调 `userSeatAudit`:
                // mackId 是申请记录 ID,**不是 userId**;auditStatus 1 同意 / 2 拒绝。
                try await SeatService.auditSeatApplication(mackId: applicant.id, approved: approved)
                await MainActor.run {
                    onAudit?(applicant, approved)
                }
            } catch {
                await MainActor.run {
                    if let index {
                        applicants.insert(applicant, at: min(index, applicants.count))
                        tableView.reloadData()
                        emptyLabel.isHidden = !applicants.isEmpty
                    }
                    Log.error("审批失败:\((error as? LocalizedError)?.errorDescription ?? "")")
                }
            }
        }
    }
}

// MARK: - 数据源

extension ApplyAuditSheet: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        applicants.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: ApplicantCell.reuseID, for: indexPath)
        guard let cell = cell as? ApplicantCell else { return cell }

        let applicant = applicants[indexPath.row]
        cell.configure(with: applicant)
        cell.onApprove = { [weak self] in self?.audit(applicant, approved: true) }
        cell.onReject = { [weak self] in self?.audit(applicant, approved: false) }
        return cell
    }
}

// MARK: - 单元格

private final class ApplicantCell: UITableViewCell {

    static let reuseID = "ApplicantCell"

    private let avatarView = UIImageView()
    private let nameLabel = UILabel()
    private let seatLabel = UILabel()
    private let approveButton = UIButton(type: .system)
    private let rejectButton = UIButton(type: .system)

    var onApprove: (() -> Void)?
    var onReject: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = .clear
        selectionStyle = .none
        contentView.backgroundColor = Theme.Color.surfaceElevated
        contentView.layer.cornerRadius = Theme.Metric.cornerMedium

        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 20
        avatarView.backgroundColor = Theme.Color.surface
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(avatarView)

        nameLabel.font = Theme.Font.body
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        seatLabel.font = Theme.Font.caption
        seatLabel.textColor = Theme.Color.textTertiary
        seatLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(seatLabel)

        rejectButton.setTitle("拒绝", for: .normal)
        rejectButton.titleLabel?.font = Theme.Font.footnote
        rejectButton.setTitleColor(Theme.Color.textSecondary, for: .normal)
        rejectButton.layer.borderWidth = 1
        rejectButton.layer.borderColor = Theme.Color.separator.cgColor
        rejectButton.layer.cornerRadius = 15
        rejectButton.addTarget(self, action: #selector(rejectTapped), for: .touchUpInside)
        rejectButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(rejectButton)

        approveButton.setTitle("同意", for: .normal)
        approveButton.titleLabel?.font = Theme.Font.footnote
        approveButton.setTitleColor(.white, for: .normal)
        approveButton.backgroundColor = Theme.Color.brand
        approveButton.layer.cornerRadius = 15
        approveButton.addTarget(self, action: #selector(approveTapped), for: .touchUpInside)
        approveButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(approveButton)

        NSLayoutConstraint.activate([
            avatarView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            avatarView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 40),
            avatarView.heightAnchor.constraint(equalToConstant: 40),

            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 10),
            nameLabel.topAnchor.constraint(equalTo: avatarView.topAnchor, constant: 2),

            seatLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            seatLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),

            approveButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            approveButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            approveButton.widthAnchor.constraint(equalToConstant: 56),
            approveButton.heightAnchor.constraint(equalToConstant: 30),

            rejectButton.trailingAnchor.constraint(equalTo: approveButton.leadingAnchor, constant: -8),
            rejectButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            rejectButton.widthAnchor.constraint(equalToConstant: 56),
            rejectButton.heightAnchor.constraint(equalToConstant: 30)
        ])
    }

    func configure(with applicant: SeatApplicant) {
        nameLabel.text = applicant.nickname
        seatLabel.text = applicant.seatText
        avatarView.setImage(url: applicant.avatar.flatMap(URL.init(string:)))
    }

    @objc private func approveTapped() { onApprove?() }
    @objc private func rejectTapped() { onReject?() }
}
