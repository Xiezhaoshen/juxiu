import UIKit
import CoreImage

/// 邀请好友分享页。对应安卓 `InviteFriendNewActivity` / `InviteFriendsActivity`:
/// 展示宣传图与二维码,可复制链接或调起系统分享。
final class InviteShareViewController: BaseViewController {

    private let account: InviteAccount?
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let bannerView = UIImageView()
    private let codeLabel = UILabel()
    private let qrView = UIImageView()
    private let copyButton = WithdrawUI.primaryButton(title: "复制邀请链接")
    private let shareButton = WithdrawUI.secondaryButton(title: "分享给好友")
    private let hintLabel = UILabel()

    private var bannerImages: [String] = []
    private var bannerIndex = 0

    init(account: InviteAccount?) {
        self.account = account
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "邀请好友"
        setupUI()
        renderQR()
        loadBanners()
    }

    private func setupUI() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 14
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20)
        ])

        bannerView.contentMode = .scaleAspectFill
        bannerView.clipsToBounds = true
        bannerView.layer.cornerRadius = Theme.Metric.cornerLarge
        bannerView.backgroundColor = Theme.Color.surface
        bannerView.translatesAutoresizingMaskIntoConstraints = false
        bannerView.heightAnchor.constraint(equalToConstant: 180).isActive = true
        bannerView.isHidden = true
        contentStack.addArrangedSubview(bannerView)

        let card = UIView()
        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerLarge

        qrView.contentMode = .scaleAspectFit
        qrView.backgroundColor = .white
        qrView.layer.cornerRadius = 12
        qrView.clipsToBounds = true
        qrView.translatesAutoresizingMaskIntoConstraints = false

        codeLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 17, weight: .semibold)
        codeLabel.textColor = Theme.Color.textPrimary
        codeLabel.textAlignment = .center
        codeLabel.numberOfLines = 0
        codeLabel.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView(arrangedSubviews: [qrView, codeLabel])
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            qrView.widthAnchor.constraint(equalToConstant: 180),
            qrView.heightAnchor.constraint(equalToConstant: 180),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16)
        ])
        contentStack.addArrangedSubview(card)

        copyButton.addTarget(self, action: #selector(copyTapped), for: .touchUpInside)
        shareButton.addTarget(self, action: #selector(shareTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(copyButton)
        contentStack.addArrangedSubview(shareButton)

        hintLabel.font = Theme.Font.caption
        hintLabel.textColor = Theme.Color.textTertiary
        hintLabel.numberOfLines = 0
        hintLabel.text = "好友注册时填写你的邀请码即可绑定邀请关系。"
        contentStack.addArrangedSubview(hintLabel)
    }

    private var shareURL: URL? {
        account?.shareURL()
    }

    private func renderQR() {
        if let account {
            codeLabel.text = "邀请码: \(account.inviteCode.isEmpty ? "—" : account.inviteCode)"
        } else {
            codeLabel.text = "邀请码暂不可用"
        }

        guard let shareURL else {
            qrView.image = nil
            return
        }
        qrView.image = Self.makeQRCode(shareURL.absoluteString)
    }

    private func loadBanners() {
        Task {
            do {
                let images = try await InviteService.fetchShareBanners()
                await MainActor.run {
                    self.bannerImages = images
                    self.showBannerIfNeeded()
                }
            } catch {
                Log.warn("邀请宣传图加载失败:\((error as? LocalizedError)?.errorDescription ?? "")")
            }
        }
    }

    private func showBannerIfNeeded() {
        guard bannerImages.indices.contains(bannerIndex),
              let url = URL(string: bannerImages[bannerIndex]) else { return }
        bannerView.setImage(url: url)
        bannerView.isHidden = false
    }

    @objc private func copyTapped() {
        guard let shareURL else {
            showToast("邀请链接暂不可用")
            return
        }
        UIPasteboard.general.string = shareURL.absoluteString
        showToast("邀请链接已复制")
    }

    @objc private func shareTapped() {
        guard let shareURL else {
            showToast("邀请链接暂不可用")
            return
        }
        let activity = UIActivityViewController(activityItems: [shareURL], applicationActivities: nil)
        if let popover = activity.popoverPresentationController {
            popover.sourceView = shareButton
            popover.sourceRect = shareButton.bounds
        }
        present(activity, animated: true)
    }

    /// 用 CoreImage 生成二维码。安卓用 ZXing;这里的产物一致,不需要额外依赖。
    static func makeQRCode(_ text: String) -> UIImage? {
        guard let data = text.data(using: .utf8),
              let filter = CIFilter(name: "CIQRCodeGenerator") else {
            return nil
        }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }

        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let context = CIContext(options: nil)
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}
