import UIKit

/// 系统 / 公会消息详情。
///
/// 安卓 `MessageDetailActivity` 不请求接口,而是直接展示列表页传进来的
/// `SystemMessageBean.Records`(标题 / 时间 / HTML 正文)。后端 `message/systemDetails`
/// 实际是「未读统计」接口(返回 `UnreadCountVO`),不是消息详情,所以这里也不存在
/// 可调用的详情接口,只能沿用列表数据。
final class SystemMessageDetailViewController: BaseViewController {

    private let item: GuildMessageItem

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let titleLabel = UILabel()
    private let timeLabel = UILabel()
    private let coverView = UIImageView()
    private let contentLabel = UILabel()

    init(item: GuildMessageItem) {
        self.item = item
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "详情"
        setupUI()
        render()
    }

    private func setupUI() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        titleLabel.font = Theme.Font.headline
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.numberOfLines = 0
        contentStack.addArrangedSubview(titleLabel)

        timeLabel.font = Theme.Font.caption
        timeLabel.textColor = Theme.Color.textTertiary
        contentStack.addArrangedSubview(timeLabel)

        coverView.contentMode = .scaleAspectFill
        coverView.clipsToBounds = true
        coverView.layer.cornerRadius = Theme.Metric.cornerMedium
        coverView.backgroundColor = Theme.Color.surfaceElevated
        let coverHeight = coverView.heightAnchor.constraint(equalToConstant: 180)
        coverHeight.priority = .defaultHigh
        coverHeight.isActive = true
        contentStack.addArrangedSubview(coverView)

        contentLabel.font = Theme.Font.body
        contentLabel.textColor = Theme.Color.textPrimary
        contentLabel.numberOfLines = 0
        contentStack.addArrangedSubview(contentLabel)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16)
        ])
    }

    private func render() {
        titleLabel.text = item.title
        timeLabel.text = item.time
        timeLabel.isHidden = item.time.isEmpty

        coverView.setImage(url: item.imageURL)
        coverView.isHidden = item.imageURL == nil

        contentLabel.attributedText = Self.renderedContent(item.content)
    }

    /// 后端的公告正文是 HTML(安卓用 `Html.fromHtml`),这里同样按 HTML 解析;
    /// 解析失败时退回纯文本,保证不会因为脏标签把详情页整页弄空。
    private static func renderedContent(_ raw: String) -> NSAttributedString {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return NSAttributedString(
                string: "暂无内容",
                attributes: [
                    .font: Theme.Font.body,
                    .foregroundColor: Theme.Color.textTertiary
                ]
            )
        }

        guard let data = trimmed.data(using: .utf8),
              let html = try? NSAttributedString(
                data: data,
                options: [
                    .documentType: NSAttributedString.DocumentType.html,
                    .characterEncoding: String.Encoding.utf8.rawValue
                ],
                documentAttributes: nil
              ) else {
            return NSAttributedString(
                string: trimmed,
                attributes: [
                    .font: Theme.Font.body,
                    .foregroundColor: Theme.Color.textPrimary
                ]
            )
        }

        let result = NSMutableAttributedString(attributedString: html)
        result.addAttributes(
            [
                .font: Theme.Font.body,
                .foregroundColor: Theme.Color.textPrimary
            ],
            range: NSRange(location: 0, length: result.length)
        )
        return result
    }
}
