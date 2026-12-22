import UIKit

/// 联系我们(对应 Android user-lib `ContactUsActivity`)。
///
/// 数据来自 `config/queryByConfigGroup?configGroup=contactUs`,
/// 字段与 Android `ContactUsBean` 一致:
/// `website / email / addr / platformPhone / platformWx / workingHours`。
/// 平台电话与平台微信支持一键复制。
final class ContactUsViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()

    private var info = ContactInfo(website: "", email: "", addr: "", phone: "", wx: "", workingHours: "")

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "联系我们"
        setupUI()
        Task { await load() }
    }

    // MARK: - 构建

    private func setupUI() {
        scrollView.alwaysBounceVertical = true
        scrollView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        emptyLabel.text = "正在加载…"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    // MARK: - 数据

    @objc private func pullToRefresh() {
        Task { await load() }
    }

    private func load() async {
        do {
            let result = try await SupportService.fetchContactInfo()
            await MainActor.run {
                refreshControl.endRefreshing()
                info = result
                render(result)
            }
        } catch {
            await MainActor.run {
                refreshControl.endRefreshing()
                if !info.hasAnyValue {
                    emptyLabel.text = "联系方式加载失败，请下拉重试"
                    emptyLabel.isHidden = false
                }
                showError(error)
            }
        }
    }

    private func render(_ info: ContactInfo) {
        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        guard info.hasAnyValue else {
            emptyLabel.text = "暂无联系方式"
            emptyLabel.isHidden = false
            return
        }

        emptyLabel.isHidden = true

        let groupRows: [(title: String, value: String, copyable: Bool)] = [
            ("网站", info.website, false),
            ("公司邮箱", info.email, false),
            ("公司地址", info.addr, false),
            ("工作时间", info.workingHours, false)
        ].filter { !$0.value.isEmpty }

        if !groupRows.isEmpty {
            let group = makeGroupCard(groupRows)
            contentStack.addArrangedSubview(group)
        }

        if !info.phone.isEmpty {
            let phoneCard = makeCard(rows: [
                makeTextRow(title: "平台电话", value: info.phone, copyable: true) { [weak self] in
                    self?.copyText(info.phone)
                }
            ])
            contentStack.addArrangedSubview(phoneCard)
        }

        if !info.wx.isEmpty {
            let wxCard = makeCard(rows: [
                makeTextRow(title: "平台微信", value: info.wx, copyable: true) { [weak self] in
                    self?.copyText(info.wx)
                }
            ])
            contentStack.addArrangedSubview(wxCard)
        }
    }

    private func makeGroupCard(_ rows: [(title: String, value: String, copyable: Bool)]) -> UIView {
        let views = rows.map { row in
            makeTextRow(title: row.title, value: row.value, copyable: row.copyable, onCopy: nil)
        }
        return makeCard(rows: views)
    }

    private func makeCard(rows: [UIView]) -> UIView {
        let card = UIView()
        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerLarge

        let stack = UIStackView()
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        for (index, row) in rows.enumerated() {
            stack.addArrangedSubview(row)
            if index < rows.count - 1 {
                stack.addArrangedSubview(makeSeparator())
            }
        }

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor)
        ])
        return card
    }

    private func makeSeparator() -> UIView {
        let line = UIView()
        line.backgroundColor = Theme.Color.separator
        line.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        return line
    }

    private func makeTextRow(title: String,
                             value: String,
                             copyable: Bool,
                             onCopy: (() -> Void)?) -> UIView {
        let container = UIView()

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = Theme.Font.caption
        titleLabel.textColor = Theme.Color.textTertiary
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(titleLabel)

        let valueLabel = UILabel()
        valueLabel.text = value
        valueLabel.font = Theme.Font.body
        valueLabel.textColor = Theme.Color.textPrimary
        valueLabel.numberOfLines = 0
        valueLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(valueLabel)

        if copyable {
            let button = CopyButton(type: .system)
            button.setTitle("复制", for: .normal)
            button.titleLabel?.font = Theme.Font.footnote
            button.setTitleColor(Theme.Color.brand, for: .normal)
            button.onTap = onCopy
            button.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(button)

            NSLayoutConstraint.activate([
                titleLabel.topAnchor.constraint(equalTo: container.topAnchor, constant: 12),
                titleLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 14),
                titleLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -14),

                valueLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
                valueLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
                valueLabel.trailingAnchor.constraint(lessThanOrEqualTo: button.leadingAnchor, constant: -8),
                valueLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -12),

                button.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -14),
                button.centerYAnchor.constraint(equalTo: valueLabel.centerYAnchor)
            ])
        } else {
            NSLayoutConstraint.activate([
                titleLabel.topAnchor.constraint(equalTo: container.topAnchor, constant: 12),
                titleLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 14),
                titleLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -14),

                valueLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
                valueLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
                valueLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
                valueLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -12)
            ])
        }

        return container
    }

    private func copyText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        UIPasteboard.general.string = trimmed
        showToast("复制成功")
    }
}

// MARK: - 复制按钮

private final class CopyButton: UIButton {

    var onTap: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapped() {
        onTap?()
    }
}
