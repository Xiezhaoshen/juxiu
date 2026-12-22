import UIKit

/// 礼物活动(首充礼物 / 赠送数量 / 礼物福利 / 冠名记录)。
final class GiftActivityViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private var isLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "礼物活动"
        setupUI()
        load()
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

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16)
        ])
    }

    private func load() {
        guard !isLoading else { return }
        isLoading = true
        showLoading("加载活动")
        let currentUserId = AuthManager.shared.currentUser?.id ?? ""
        Task {
            async let first = GiftActivityService.fetchFirstGoods()
            async let nums = GiftActivityService.fetchSendNums()
            async let weal = GiftActivityService.fetchWeal()
            do {
                let namingItems: [GiftNamingLog]
                if currentUserId.isEmpty {
                    namingItems = []
                } else {
                    namingItems = try await GiftActivityService.fetchNamingList(toUserId: currentUserId)
                }
                let (firstGoods, sendNums, wealItems) = try await (first, nums, weal)
                await MainActor.run {
                    self.isLoading = false
                    self.hideLoading()
                    self.render(firstGoods: firstGoods,
                                sendNums: sendNums,
                                wealItems: wealItems,
                                namingItems: namingItems)
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func render(firstGoods: [GiftFirstGoods],
                        sendNums: [GiftSendNumOption],
                        wealItems: [GiftWealItem],
                        namingItems: [GiftNamingLog]) {
        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        contentStack.addArrangedSubview(makeSectionTitle("首充礼物"))
        if firstGoods.isEmpty {
            contentStack.addArrangedSubview(makeLine("暂无首充礼物"))
        } else {
            for item in firstGoods {
                contentStack.addArrangedSubview(makeLine("\(item.name) × \(item.goodsNum)（限 \(item.dayNum) 天）"))
            }
        }

        contentStack.addArrangedSubview(makeSectionTitle("可选赠送数量"))
        contentStack.addArrangedSubview(makeLine(sendNums.isEmpty
            ? "暂无配置"
            : sendNums.map { "\($0.num)" }.joined(separator: " / ")))

        contentStack.addArrangedSubview(makeSectionTitle("礼物福利"))
        if wealItems.isEmpty {
            contentStack.addArrangedSubview(makeLine("暂无礼物福利"))
        } else {
            for item in wealItems {
                let gain = item.gainGoodsName.isEmpty ? "" : " → \(item.gainGoodsName)"
                contentStack.addArrangedSubview(makeLine("\(item.goodsName)\(gain)（\(item.integralNum)）"))
            }
        }

        contentStack.addArrangedSubview(makeSectionTitle("我的冠名记录"))
        if namingItems.isEmpty {
            contentStack.addArrangedSubview(makeLine("暂无冠名记录"))
        } else {
            for item in namingItems {
                let period = [item.startDate, item.endDate]
                    .filter { !$0.isEmpty }
                    .joined(separator: " ~ ")
                contentStack.addArrangedSubview(makeLine("\(item.goodsName) · \(item.namingName) \(period)"))
            }
        }
    }

    private func makeSectionTitle(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = Theme.Font.caption
        label.textColor = Theme.Color.textTertiary
        return label
    }

    private func makeLine(_ text: String) -> UIView {
        let label = UILabel()
        label.text = text
        label.font = Theme.Font.footnote
        label.textColor = Theme.Color.textPrimary
        label.numberOfLines = 0
        label.backgroundColor = Theme.Color.surface
        label.layer.cornerRadius = Theme.Metric.cornerMedium
        label.layer.masksToBounds = true
        label.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return label
    }
}
