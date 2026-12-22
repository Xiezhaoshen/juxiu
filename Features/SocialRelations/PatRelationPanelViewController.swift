import UIKit

/// 「拍拍关系」面板。
///
/// 对应 Android `UserFriendPatFragment`:
/// - `GET user/userExtend/patListBy` (`toUserId`) → 拍拍关系
/// - `GET user/userExtend/handListBy` (`toUserId`) → 牵手关系
final class PatRelationPanelViewController: BaseViewController, SocialReloadable {

    private let userId: String
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let refreshControl = UIRefreshControl()
    private var isLoading = false

    init(userId: String) {
        self.userId = userId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        reloadData()
    }

    private func setupUI() {
        scrollView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16)
        ])
    }

    @objc private func pullToRefresh() {
        reloadData()
    }

    func reloadData() {
        guard !isLoading else { return }
        isLoading = true
        Task { await load() }
    }

    private func load() async {
        var pats: [SocialPatRelation] = []
        var hands: [SocialPatRelation] = []
        var firstError: Error?

        do {
            pats = try await SocialRelationsService.fetchPatRelations(userId: userId, pageSize: 50)
        } catch {
            firstError = error
        }
        do {
            hands = try await SocialRelationsService.fetchHandRelations(userId: userId, pageSize: 50)
        } catch {
            if firstError == nil { firstError = error }
        }

        await MainActor.run {
            self.isLoading = false
            self.refreshControl.endRefreshing()
            self.render(pats: pats, hands: hands)
            if pats.isEmpty && hands.isEmpty, let firstError {
                self.showError(firstError)
            }
        }
    }

    // MARK: - 渲染

    private func render(pats: [SocialPatRelation], hands: [SocialPatRelation]) {
        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        contentStack.addArrangedSubview(makeSectionTitle("拍拍关系"))
        if pats.isEmpty {
            contentStack.addArrangedSubview(makeEmptyLabel("暂无拍拍关系"))
        } else {
            for item in pats {
                contentStack.addArrangedSubview(makeRelationRow(item))
            }
        }

        contentStack.addArrangedSubview(makeSectionTitle("牵手关系"))
        if hands.isEmpty {
            contentStack.addArrangedSubview(makeEmptyLabel("暂无牵手关系"))
        } else {
            for item in hands {
                contentStack.addArrangedSubview(makeRelationRow(item))
            }
        }
    }

    private func makeRelationRow(_ item: SocialPatRelation) -> UIView {
        let button = UIButton(type: .custom)
        button.backgroundColor = Theme.Color.surface
        button.layer.cornerRadius = Theme.Metric.cornerMedium
        button.heightAnchor.constraint(equalToConstant: 62).isActive = true

        let imageView = UIImageView()
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 21
        imageView.backgroundColor = Theme.Color.surfaceElevated
        setAvatar(imageView, url: item.userAvatar)
        imageView.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(imageView)

        let nameLabel = UILabel()
        nameLabel.text = item.userName
        nameLabel.font = Theme.Font.body
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(nameLabel)

        let detailLabel = UILabel()
        detailLabel.text = item.subtitle
        detailLabel.font = Theme.Font.caption
        detailLabel.textColor = Theme.Color.textTertiary
        detailLabel.numberOfLines = 1
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(detailLabel)

        let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
        chevron.tintColor = Theme.Color.textTertiary
        chevron.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(chevron)

        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 12),
            imageView.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 42),
            imageView.heightAnchor.constraint(equalToConstant: 42),

            nameLabel.topAnchor.constraint(equalTo: button.topAnchor, constant: 12),
            nameLabel.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -8),

            detailLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            detailLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            detailLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -8),

            chevron.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -14),
            chevron.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 12),
            chevron.heightAnchor.constraint(equalToConstant: 16)
        ])

        if !item.toUserId.isEmpty {
            button.addAction(UIAction { [weak self] _ in
                self?.openProfile(userId: item.toUserId)
            }, for: .touchUpInside)
        }
        return button
    }

    private func makeSectionTitle(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = Theme.Font.caption
        label.textColor = Theme.Color.textTertiary
        return label
    }

    private func makeEmptyLabel(_ text: String) -> UIView {
        let label = UILabel()
        label.text = text
        label.font = Theme.Font.footnote
        label.textColor = Theme.Color.textTertiary
        label.textAlignment = .center
        let container = UIView()
        container.addSubview(label)
        label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: container.topAnchor, constant: 28),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -28),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])
        return container
    }

    private func setAvatar(_ imageView: UIImageView, url: String?) {
        if let url, !url.isEmpty, let parsed = URL(string: url) {
            imageView.contentMode = .scaleAspectFill
            imageView.setImage(url: parsed)
        } else {
            imageView.contentMode = .scaleAspectFit
            imageView.image = UIImage(systemName: "person.crop.circle.fill")
            imageView.tintColor = Theme.Color.textTertiary
        }
    }

    private func openProfile(userId: String) {
        guard !userId.isEmpty else { return }
        navigationController?.pushViewController(UserProfileViewController(userId: userId), animated: true)
    }
}
