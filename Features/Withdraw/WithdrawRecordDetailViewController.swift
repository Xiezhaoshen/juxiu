import UIKit

/// 单条提现记录详情。数据直接来自列表接口的 `rows` 元素。
final class WithdrawRecordDetailViewController: BaseViewController {

    private let record: WithdrawRecord
    private let scrollView = UIScrollView()
    private let stack = UIStackView()

    init(record: WithdrawRecord) {
        self.record = record
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "提现详情"
        setupUI()
    }

    private func setupUI() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        stack.axis = .vertical
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20)
        ])

        addRow(title: "提现方式", value: record.methodTitle, valueColor: Theme.Color.textPrimary)
        addRow(title: "申请时间", value: record.createTime, valueColor: Theme.Color.textPrimary)
        addRow(title: "提现金额", value: "¥\(WithdrawFormatter.money(record.money))", valueColor: Theme.Color.androidAccent)
        addRow(title: "手续费", value: "¥\(WithdrawFormatter.money(record.serviceChargeNum))", valueColor: Theme.Color.textPrimary)
        addRow(title: "实际到账", value: "¥\(WithdrawFormatter.money(record.realMoney))", valueColor: Theme.Color.textPrimary)
        addRow(title: "消耗星钻", value: "\(WithdrawFormatter.diamonds(record.integralNum)) 星钻", valueColor: Theme.Color.textPrimary)
        addRow(title: "状态", value: record.statusText, valueColor: statusColor)

        if !record.auditOpinion.isEmpty {
            addRow(title: "审核意见", value: record.auditOpinion, valueColor: Theme.Color.textPrimary)
        }
        if !record.failureReason.isEmpty {
            addRow(title: "失败原因", value: record.failureReason, valueColor: Theme.Color.brand)
        }

        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.heightAnchor.constraint(equalToConstant: 12).isActive = true
        stack.addArrangedSubview(spacer)

        let hint = UILabel()
        hint.font = Theme.Font.caption
        hint.textColor = Theme.Color.textTertiary
        hint.numberOfLines = 0
        hint.text = hintText
        hint.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(hint)
    }

    private var statusColor: UIColor {
        switch record.status {
        case 2: return Theme.Color.success
        case 1: return Theme.Color.brand
        default: return Theme.Color.gold
        }
    }

    private var hintText: String {
        switch record.status {
        case 0:
            return "提现申请已提交，正在等待人工审核。审核通过后会按打款流程处理。"
        case 1:
            return "本次提现审核未通过，请查看审核意见；被驳回的星钻一般会退回余额。"
        case 2:
            return "本次提现审核已通过，请留意收款账户到账情况。"
        default:
            return "提现状态以后端最新记录为准。"
        }
    }

    private func addRow(title: String, value: String, valueColor: UIColor) {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 12

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = Theme.Font.footnote
        titleLabel.textColor = Theme.Color.textTertiary
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)

        let valueLabel = UILabel()
        valueLabel.text = value.isEmpty ? "—" : value
        valueLabel.font = Theme.Font.body
        valueLabel.textColor = valueColor
        valueLabel.textAlignment = .right
        valueLabel.numberOfLines = 0

        row.addArrangedSubview(titleLabel)
        row.addArrangedSubview(valueLabel)

        let container = UIView()
        container.backgroundColor = Theme.Color.surface
        container.layer.cornerRadius = Theme.Metric.cornerMedium
        container.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)
        row.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: container.topAnchor, constant: 12),
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -14),
            row.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -12)
        ])
        stack.addArrangedSubview(container)
        stack.setCustomSpacing(10, after: container)
    }
}
